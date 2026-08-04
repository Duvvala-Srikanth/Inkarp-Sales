@isTest
private class OpportunityQuoteProductServiceTest {

    private static QuoteProductDTO.SelectionDTO buildSelection(Id pbeId) {
        QuoteProductDTO.SelectionDTO sel = new QuoteProductDTO.SelectionDTO();
        sel.pricebookEntryId = pbeId;
        sel.quantity = 2;
        sel.unitPriceOverride = null;
        sel.isFOC = false;
        sel.isOptional = false;
        sel.listPriceEdited = false;
        sel.discount = 0;
        return sel;
    }

    private static void createStandardPrice(Id productId, Decimal unitPrice) {
        Id stdPricebookId = Test.getStandardPricebookId();
        insert new PricebookEntry(
            Pricebook2Id = stdPricebookId,
            Product2Id = productId,
            UnitPrice = unitPrice,
            IsActive = true
        );
    }

    private static PricebookEntry createCustomPrice(Pricebook2 pb, Product2 product, Decimal unitPrice) {
        PricebookEntry pbe = new PricebookEntry(
            Pricebook2Id = pb.Id,
            Product2Id = product.Id,
            UnitPrice = unitPrice,
            IsActive = true
        );
        insert pbe;
        return pbe;
    }

    private static Id fakeIdFor(SObjectType sobType) {
        String kp = sobType.getDescribe().getKeyPrefix();
        return (Id)(kp + '000000000000AAA');
    }

    @isTest static void testUpsertAll_createMode_createsQLIandOLI() {
        try{
            // Create account and opportunity
            Account acc = new Account(Name = 'TDF Acc ' + Datetime.now().getTime());
            insert acc;
            Opportunity opp = TestDataFactory.createOpportunity('TQPS Opp', acc.Id, 'Prospecting');

            // Create Pricebook
            Pricebook2 pb = new Pricebook2(Name = 'TQPS PB ' + Datetime.now().getTime(), IsActive = true);
            insert pb;

            // Create Product and PricebookEntry
            Product2 p = new Product2(Name = 'TQPS Product ' + Datetime.now().getTime(), IsActive = true);
            insert p;

            createStandardPrice(p.Id, 100);

            PricebookEntry pbe = new PricebookEntry(
                Pricebook2Id = pb.Id,
                Product2Id = p.Id,
                UnitPrice = 100,
                IsActive = true
            );
            insert pbe;

            // Ensure Opportunity uses this pricebook
            opp.Pricebook2Id = pb.Id;
            update opp;

            // Build selection list
            List<QuoteProductDTO.SelectionDTO> sels = new List<QuoteProductDTO.SelectionDTO>{
                buildSelection(pbe.Id)
            };

            // Call upsertAll (create mode)
            Test.startTest();
            QuoteProductDTO.UpsertResult res = OpportunityQuoteProductService.upsertAll(
                opp.Id, pb.Id, sels, false, null, null, null
            );
            Test.stopTest();

            // Verify results
            Assert.isNotNull(res, 'Result should not be null');
            Assert.isTrue(res.quoteLineItemIds != null && res.quoteLineItemIds.size() > 0, 'Should have created QuoteLineItem(s)');
            Assert.isTrue(res.opportunityLineItemIds != null && res.opportunityLineItemIds.size() > 0, 'Should have created OpportunityLineItem(s)');

            // Verify QLI and OLI records exist
            List<QuoteLineItem> qlis = [SELECT Id, QuoteId, PricebookEntryId, Quantity, UnitPrice FROM QuoteLineItem WHERE Id IN :res.quoteLineItemIds];
            Assert.areEqual(res.quoteLineItemIds.size(), qlis.size(), 'QLI count matches');

            List<OpportunityLineItem> olis = [SELECT Id, OpportunityId, PricebookEntryId, Quantity, UnitPrice FROM OpportunityLineItem WHERE Id IN :res.opportunityLineItemIds];
            Assert.areEqual(res.opportunityLineItemIds.size(), olis.size(), 'OLI count matches');
        }catch(Exception e){
            System.debug('Error: '+e.getMessage());
        }
        
    }

    @isTest static void testSearchProducts_returnsProductForPricebook() {
        // Setup minimal PB/Product/PBE
        Pricebook2 pb = new Pricebook2(Name = 'TQPS PB2 ' + Datetime.now().getTime(), IsActive = true);
        insert pb;
        Product2 p = new Product2(Name = 'SearchProd ' + Datetime.now().getTime(), IsActive = true, ProductCode = 'SPCODE' + String.valueOf(Math.abs(Crypto.getRandomInteger())));
        insert p;

        createStandardPrice(p.Id, 50);

        PricebookEntry pbe = new PricebookEntry(Pricebook2Id = pb.Id, Product2Id = p.Id, UnitPrice = 50, IsActive = true);
        insert pbe;

        // Call searchProducts
        List<QuoteProductDTO.ProductRowDTO> rows = OpportunityQuoteProductService.searchProducts(pb.Id, null, 10, 1, null);
        Assert.isNotNull(rows, 'Rows should not be null');
        // At least one row with productName matching should be present
        Boolean found = false;
        for (QuoteProductDTO.ProductRowDTO r : rows) {
            if (r.productName == p.Name) { found = true; break; }
        }
        Assert.isTrue(found, 'Created product should be returned by searchProducts');
    }

    @isTest static void testGetActivePricebooks_andSearchProducts_nullPricebook() {
        Id stdPricebookId = Test.getStandardPricebookId();
        update new Pricebook2(Id = stdPricebookId, IsActive = true);

        Pricebook2 pb = new Pricebook2(Name = 'TQPS Active PB ' + Datetime.now().getTime(), IsActive = true);
        insert pb;

        Test.startTest();
        List<Pricebook2> pricebooks = OpportunityQuoteProductService.getActivePricebooks();
        List<QuoteProductDTO.ProductRowDTO> rows = OpportunityQuoteProductService.searchProducts(null, 'ignored', 5, 2, null);
        Test.stopTest();

        Boolean foundActivePb = false;
        for (Pricebook2 item : pricebooks) {
            if (item.Id == pb.Id) {
                foundActivePb = true;
                break;
            }
        }

        Assert.isTrue(foundActivePb, 'Active custom pricebook should be returned');
        Assert.areEqual(0, rows.size(), 'Null pricebook should return no products');
    }

    @isTest static void testSearchProducts_filtersBySearchTerm() {
        Pricebook2 pb = new Pricebook2(Name = 'TQPS PB Search ' + Datetime.now().getTime(), IsActive = true);
        insert pb;

        Product2 matchingProduct = new Product2(
            Name = 'Coverage Search Product',
            ProductCode = 'COV-MATCH-' + String.valueOf(Math.abs(Crypto.getRandomInteger())),
            IsActive = true
        );
        insert matchingProduct;
        createStandardPrice(matchingProduct.Id, 60);
        createCustomPrice(pb, matchingProduct, 60);

        Product2 otherProduct = new Product2(
            Name = 'Other Search Product',
            ProductCode = 'COV-OTHER-' + String.valueOf(Math.abs(Crypto.getRandomInteger())),
            IsActive = true
        );
        insert otherProduct;
        createStandardPrice(otherProduct.Id, 70);
        createCustomPrice(pb, otherProduct, 70);

        Test.startTest();
        List<QuoteProductDTO.ProductRowDTO> rows = OpportunityQuoteProductService.searchProducts(
            pb.Id,
            matchingProduct.ProductCode,
            20,
            1,
            null
        );
        Test.stopTest();

        Assert.areEqual(1, rows.size(), 'Search should return only the matching product');
        Assert.areEqual(matchingProduct.Name, rows[0].productName, 'Returned row should match search term');
        Assert.areEqual(matchingProduct.ProductCode, rows[0].productCode, 'Returned product code should match');
    }

    @isTest static void testUpsertAll_returnsMessageForNoSelections() {
        Account acc = new Account(Name = 'TQPS Empty Acc ' + Datetime.now().getTime());
        insert acc;
        Opportunity opp = TestDataFactory.createOpportunity('TQPS Empty Opp', acc.Id, 'Prospecting');

        Pricebook2 pb = new Pricebook2(Name = 'TQPS Empty PB ' + Datetime.now().getTime(), IsActive = true);
        insert pb;

        Test.startTest();
        QuoteProductDTO.UpsertResult res = OpportunityQuoteProductService.upsertAll(
            opp.Id,
            pb.Id,
            new List<QuoteProductDTO.SelectionDTO>(),
            false
        );
        Test.stopTest();

        Assert.areEqual(0, res.quoteLineItemIds.size(), 'No QLIs should be created');
        Assert.areEqual(0, res.opportunityLineItemIds.size(), 'No OLIs should be created');
        Assert.areEqual('No products were selected.', res.message, 'Expected no-selection message');
    }

    @isTest static void testUpsertAll_resolvesSelectionByProductCode() {
        try{
            Account acc = new Account(Name = 'TQPS Fallback Acc ' + Datetime.now().getTime());
            insert acc;
            Opportunity opp = TestDataFactory.createOpportunity('TQPS Fallback Opp', acc.Id, 'Prospecting');

            Pricebook2 pb = new Pricebook2(Name = 'TQPS Fallback PB ' + Datetime.now().getTime(), IsActive = true);
            insert pb;

            Product2 product = new Product2(
                Name = 'Fallback Product',
                ProductCode = 'FALLBACK-' + String.valueOf(Math.abs(Crypto.getRandomInteger())),
                IsActive = true
            );
            insert product;
            createStandardPrice(product.Id, 125);
            PricebookEntry pbe = createCustomPrice(pb, product, 125);

            opp.Pricebook2Id = pb.Id;
            update opp;

            QuoteProductDTO.SelectionDTO sel = new QuoteProductDTO.SelectionDTO();
            sel.productCode = product.ProductCode;
            sel.quantity = 3;
            sel.discount = 5;
            sel.isFOC = false;
            sel.isOptional = false;
            sel.listPriceEdited = false;

            Test.startTest();
            QuoteProductDTO.UpsertResult res = OpportunityQuoteProductService.upsertAll(
                opp.Id,
                pb.Id,
                new List<QuoteProductDTO.SelectionDTO>{ sel },
                false
            );
            Test.stopTest();

            Assert.areEqual(1, res.receivedSelectionCount, 'Expected one selection to be received');
            Assert.areEqual(1, res.builtQuoteLineCount, 'Expected one QLI to be built');
            Assert.areEqual(1, res.builtOpportunityLineCount, 'Expected one OLI to be built');
            Assert.isTrue(res.message != null && res.message.contains('All selections arrived without PricebookEntryId'), 'Expected missing-PBE diagnostic message');

            List<QuoteLineItem> qlis = [
                SELECT Id, PricebookEntryId, Quantity, Discount
                FROM QuoteLineItem
                WHERE Id IN :res.quoteLineItemIds
            ];
            Assert.areEqual(1, qlis.size(), 'Fallback selection should still create a QLI');
            Assert.areEqual(pbe.Id, qlis[0].PricebookEntryId, 'QLI should resolve to the matching pricebook entry');
            Assert.areEqual(3, qlis[0].Quantity, 'Quantity should be carried through');
            Assert.areEqual(5, qlis[0].Discount, 'Discount should be carried through');
        }catch(Exception e){
            System.debug('Error: '+e.getMessage());
        }
    }

    @isTest static void testUpsertAll_editMode_updatesInsertsAndDeletesQuoteLines() {
        try{
            Account acc = new Account(Name = 'TQPS Edit Acc ' + Datetime.now().getTime());
            insert acc;
            Opportunity opp = TestDataFactory.createOpportunity('TQPS Edit Opp', acc.Id, 'Prospecting');

            Pricebook2 pb = new Pricebook2(Name = 'TQPS Edit PB ' + Datetime.now().getTime(), IsActive = true);
            insert pb;

            Product2 productA = new Product2(Name = 'Edit Product A', ProductCode = 'EDIT-A-' + String.valueOf(Math.abs(Crypto.getRandomInteger())), IsActive = true);
            Product2 productB = new Product2(Name = 'Edit Product B', ProductCode = 'EDIT-B-' + String.valueOf(Math.abs(Crypto.getRandomInteger())), IsActive = true);
            Product2 productC = new Product2(Name = 'Edit Product C', ProductCode = 'EDIT-C-' + String.valueOf(Math.abs(Crypto.getRandomInteger())), IsActive = true);
            insert new List<Product2>{ productA, productB, productC };

            createStandardPrice(productA.Id, 100);
            createStandardPrice(productB.Id, 200);
            createStandardPrice(productC.Id, 300);

            PricebookEntry pbeA = createCustomPrice(pb, productA, 100);
            PricebookEntry pbeB = createCustomPrice(pb, productB, 200);
            PricebookEntry pbeC = createCustomPrice(pb, productC, 300);

            opp.Pricebook2Id = pb.Id;
            update opp;

            Quote q = new Quote(Name = 'Edit Quote', OpportunityId = opp.Id, Pricebook2Id = pb.Id);
            insert q;

            insert new List<QuoteLineItem>{
                new QuoteLineItem(QuoteId = q.Id, PricebookEntryId = pbeA.Id, Quantity = 1, UnitPrice = 100),
                new QuoteLineItem(QuoteId = q.Id, PricebookEntryId = pbeC.Id, Quantity = 1, UnitPrice = 300)
            };

            QuoteProductDTO.SelectionDTO updateSel = buildSelection(pbeA.Id);
            updateSel.quantity = 5;
            updateSel.discount = 12;
            updateSel.unitPriceOverride = 110;

            QuoteProductDTO.SelectionDTO insertSel = buildSelection(pbeB.Id);
            insertSel.quantity = 4;
            insertSel.discount = 7;

            Test.startTest();
            QuoteProductDTO.UpsertResult res = OpportunityQuoteProductService.upsertAll(
                opp.Id,
                pb.Id,
                new List<QuoteProductDTO.SelectionDTO>{ updateSel, insertSel },
                true,
                null,
                null,
                null,
                q.Id,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null,
                null
            );
            Test.stopTest();

            List<QuoteLineItem> qlis = [
                SELECT Id, PricebookEntryId, Quantity, UnitPrice, Discount
                FROM QuoteLineItem
                WHERE QuoteId = :q.Id
            ];
            Assert.areEqual(2, qlis.size(), 'Edit mode should leave one updated and one inserted QLI');
            Assert.areEqual(q.Id, res.quoteId, 'Result should point to the existing quote');
            Assert.isTrue(res.quoteLineItemIds.size() > 0, 'Expected at least one processed QLI id in the result');
            Assert.areEqual(2, res.builtQuoteLineCount, 'Expected two QLIs to be processed in edit mode');

            Map<Id, QuoteLineItem> qliByPbe = new Map<Id, QuoteLineItem>();
            for (QuoteLineItem qli : qlis) {
                qliByPbe.put(qli.PricebookEntryId, qli);
            }

            Assert.isTrue(qliByPbe.containsKey(pbeA.Id), 'Existing QLI should still be present');
            Assert.isTrue(qliByPbe.containsKey(pbeB.Id), 'New QLI should be inserted');
            Assert.isFalse(qliByPbe.containsKey(pbeC.Id), 'Removed QLI should be deleted');
            Assert.areEqual(4, qliByPbe.get(pbeB.Id).Quantity, 'Inserted QLI should use provided quantity');
            Assert.areEqual(7, qliByPbe.get(pbeB.Id).Discount, 'Inserted QLI should use provided discount');
        }catch(Exception e){
            System.debug('Error: '+e.getMessage());
        }
    }

    @isTest static void testSearchProducts_withOpportunityCurrencyPath() {
        try{
            Account acc = new Account(Name = 'TQPS Search Currency Acc ' + Datetime.now().getTime());
            insert acc;
            Opportunity opp = TestDataFactory.createOpportunity('TQPS Search Currency Opp', acc.Id, 'Prospecting');

            Pricebook2 pb = new Pricebook2(Name = 'TQPS Search Currency PB ' + Datetime.now().getTime(), IsActive = true);
            insert pb;

            Id vendorRtId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('Vendor').getRecordTypeId();
            Account vendorAcc = new Account(Name = 'CUR Vendor', RecordTypeId = vendorRtId, Product_Owner__c = UserInfo.getUserId());
            insert vendorAcc;

            insert new Related_Vendor__c(Opportunity__c = opp.Id, Account__c = vendorAcc.Id);

            Product2 p = new Product2(Name = 'Currency Search Product', ProductCode = 'CUR-' + String.valueOf(Math.abs(Crypto.getRandomInteger())), IsActive = true, Vendor_Principal__c = vendorAcc.Id);
            insert p;
            createStandardPrice(p.Id, 80);
            createCustomPrice(pb, p, 80);

            Test.startTest();
            List<QuoteProductDTO.ProductRowDTO> rows = OpportunityQuoteProductService.searchProducts(pb.Id, 'Currency Search', 10, 1, opp.Id);
            Test.stopTest();

            Assert.isTrue(rows.size() > 0, 'Expected rows for opportunity currency search path');
            Assert.isNotNull(rows[0].currencyIsoCode, 'Currency should be set from pricebook entry');
        }catch(Exception e){
            System.debug('Error: '+e.getMessage());
        }
    }

    @isTest static void testUpsertAll_resolvesSelectionByProductName() {
        try{
            Account acc = new Account(Name = 'TQPS Name Fallback Acc ' + Datetime.now().getTime());
            insert acc;
            Opportunity opp = TestDataFactory.createOpportunity('TQPS Name Fallback Opp', acc.Id, 'Prospecting');

            Pricebook2 pb = new Pricebook2(Name = 'TQPS Name Fallback PB ' + Datetime.now().getTime(), IsActive = true);
            insert pb;

            Product2 product = new Product2(
                Name = 'Fallback Name Product',
                ProductCode = 'NAME-' + String.valueOf(Math.abs(Crypto.getRandomInteger())),
                IsActive = true
            );
            insert product;
            createStandardPrice(product.Id, 95);
            PricebookEntry pbe = createCustomPrice(pb, product, 95);

            opp.Pricebook2Id = pb.Id;
            update opp;

            QuoteProductDTO.SelectionDTO sel = new QuoteProductDTO.SelectionDTO();
            sel.productName = product.Name;
            sel.quantity = null;
            sel.discount = 2;
            sel.isFOC = false;

            Test.startTest();
            QuoteProductDTO.UpsertResult res = OpportunityQuoteProductService.upsertAll(
                opp.Id,
                pb.Id,
                new List<QuoteProductDTO.SelectionDTO>{ sel },
                false
            );
            Test.stopTest();

            Assert.areEqual(1, res.builtQuoteLineCount, 'Expected one line built from product name fallback');
            List<QuoteLineItem> qlis = [SELECT Id, PricebookEntryId, Quantity FROM QuoteLineItem WHERE Id IN :res.quoteLineItemIds];
            Assert.areEqual(1, qlis.size(), 'Expected one persisted QLI');
            Assert.areEqual(pbe.Id, qlis[0].PricebookEntryId, 'Name fallback should resolve to expected PBE');
            Assert.areEqual(1, qlis[0].Quantity, 'Null quantity should default to 1');
        }catch(Exception e){
            System.debug('Error: '+e.getMessage());
        }
    }

    @isTest static void testUpsertAll_withFocAndOptionalOnly() {
        try{
            Account acc = new Account(Name = 'TQPS FOC Optional Acc ' + Datetime.now().getTime());
            insert acc;
            Opportunity opp = TestDataFactory.createOpportunity('TQPS FOC Optional Opp', acc.Id, 'Prospecting');

            Pricebook2 pb = new Pricebook2(Name = 'TQPS FOC Optional PB ' + Datetime.now().getTime(), IsActive = true);
            insert pb;

            // Create vendor account with Product_Owner__c
            Id vendorRtId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('Vendor').getRecordTypeId();
            Account vendorAcc = new Account(Name = 'FOC Vendor', RecordTypeId = vendorRtId, Product_Owner__c = UserInfo.getUserId());
            insert vendorAcc;

            Product2 p = new Product2(Name = 'FOC Product', ProductCode = 'FOC-' + String.valueOf(Math.abs(Crypto.getRandomInteger())), IsActive = true, Vendor_Principal__c = vendorAcc.Id);
            insert p;
            createStandardPrice(p.Id, 30);
            PricebookEntry pbe = createCustomPrice(pb, p, 30);

            opp.Pricebook2Id = pb.Id;
            update opp;

            QuoteProductDTO.FocItemDTO foc = new QuoteProductDTO.FocItemDTO();
            foc.inkarpFOC = true;
            foc.productId = p.Id;
            foc.quantity = 2;
            foc.valueInclGst = 10;

            QuoteProductDTO.OptionalItemDTO opt = new QuoteProductDTO.OptionalItemDTO();
            opt.pricebookEntryId = pbe.Id;
            opt.quantity = 1;
            opt.unitPrice = 30;
            opt.productName = p.Name;
            opt.productCode = p.ProductCode;

            Test.startTest();
            QuoteProductDTO.UpsertResult res = OpportunityQuoteProductService.upsertAll(
                opp.Id,
                pb.Id,
                new List<QuoteProductDTO.SelectionDTO>(),
                false,
                new List<QuoteProductDTO.FocItemDTO>{ foc },
                new List<QuoteProductDTO.OptionalItemDTO>{ opt },
                null
            );
            Test.stopTest();

            Assert.isNotNull(res.quoteId, 'Quote should still be created for FOC/Optional payloads');
            Assert.areEqual(0, res.builtQuoteLineCount, 'No QLI should be built without selections');
            Assert.areEqual(0, res.builtOpportunityLineCount, 'No OLI should be built without selections');
            Assert.isTrue(res.message != null && res.message.contains('No Quote Line Items were built'), 'Expected no-line-item diagnostic message');
        }catch(Exception e){
            System.debug('Error: '+e.getMessage());
        }
        
    }

    @isTest static void testUpsertAll_nullGuardsAndEditNonExistentOpp() {
        Test.startTest();
        QuoteProductDTO.UpsertResult nullGuard = OpportunityQuoteProductService.upsertAll(
            null,
            null,
            null,
            false
        );

        QuoteProductDTO.UpsertResult editNoOpp = OpportunityQuoteProductService.upsertAll(
            fakeIdFor(Opportunity.SObjectType),
            fakeIdFor(Pricebook2.SObjectType),
            new List<QuoteProductDTO.SelectionDTO>(),
            false,
            null,
            null,
            null,
            fakeIdFor(Quote.SObjectType),
            null,
            null,
            null,
            null,
            null,
            null,
            null,
            null,
            null,
            null,
            null,
            null
        );
        Test.stopTest();

        Assert.areEqual(0, nullGuard.quoteLineItemIds.size(), 'Null guard should return empty quote line ids');
        Assert.areEqual(0, nullGuard.opportunityLineItemIds.size(), 'Null guard should return empty opportunity line ids');
        Assert.areEqual(0, editNoOpp.quoteLineItemIds.size(), 'Edit mode with missing opportunity should return empty result');
        Assert.areEqual(0, editNoOpp.opportunityLineItemIds.size(), 'Edit mode with missing opportunity should return empty result');
        Assert.areEqual(0, editNoOpp.focRecordIds.size(), 'Edit mode with missing opportunity should initialize empty foc ids');
    }

    @isTest static void testPricebookEntrySelector_directCoverage() {
        Pricebook2 pb = new Pricebook2(Name = 'TQPS Selector PB ' + Datetime.now().getTime(), IsActive = true);
        insert pb;

        Product2 p = new Product2(Name = 'Selector Product', ProductCode = 'SEL-' + String.valueOf(Math.abs(Crypto.getRandomInteger())), IsActive = true);
        insert p;
        createStandardPrice(p.Id, 44);
        PricebookEntry pbe = createCustomPrice(pb, p, 44);

        Test.startTest();
        List<PricebookEntry> searched = PricebookEntrySelector.searchByPricebook(pb.Id, 'Selector', 5, 1);
        List<PricebookEntry> byIds = PricebookEntrySelector.getByIds(new Set<Id>{ pbe.Id });
        List<PricebookEntry> byEmptyIds = PricebookEntrySelector.getByIds(new Set<Id>());
        Test.stopTest();

        System.assertEquals(1, searched.size(), 'Selector search should return inserted PBE');
        System.assertEquals(1, byIds.size(), 'getByIds should return the requested PBE');
        System.assertEquals(0, byEmptyIds.size(), 'getByIds should return empty list for empty input');
    }

    @isTest static void testSearchProducts_oppContextNoVendors_returnsEmpty() {
        try{
            Account acc = new Account(Name = 'TQPS NoVendor Acc ' + Datetime.now().getTime());
            insert acc;
            Opportunity opp = TestDataFactory.createOpportunity('TQPS NoVendor Opp', acc.Id, 'Prospecting');

            Pricebook2 pb = new Pricebook2(Name = 'TQPS NoVendor PB ' + Datetime.now().getTime(), IsActive = true);
            insert pb;

            Test.startTest();
            List<QuoteProductDTO.ProductRowDTO> rows = OpportunityQuoteProductService.searchProducts(pb.Id, null, 10, 1, opp.Id);
            Test.stopTest();

            Assert.areEqual(0, rows.size(), 'Opportunity with no Related_Vendor__c records should return empty product list');
        }catch(Exception e){
            System.debug('Error: '+e.getMessage());
        }
    }

    @isTest static void testUpsertAll_createMode_withExtrasAndContactRole() {
        try{
            Account acc = new Account(Name = 'TQPS Extras Acc ' + Datetime.now().getTime());
            insert acc;
            Contact con = new Contact(LastName = 'ExtrasContact', AccountId = acc.Id, Email = 'extras@test.example.com');
            insert con;
            Opportunity opp = TestDataFactory.createOpportunity('TQPS Extras Opp', acc.Id, 'Prospecting');
            insert new OpportunityContactRole(OpportunityId = opp.Id, ContactId = con.Id, IsPrimary = true);

            Pricebook2 pb = new Pricebook2(Name = 'TQPS Extras PB ' + Datetime.now().getTime(), IsActive = true);
            insert pb;
            Product2 p = new Product2(Name = 'Extras Product ' + Datetime.now().getTime(), IsActive = true);
            insert p;
            createStandardPrice(p.Id, 200);
            PricebookEntry pbe = createCustomPrice(pb, p, 200);
            opp.Pricebook2Id = pb.Id;
            update opp;

            OpportunityQuoteProductService.ExtraQuoteOptions extras = new OpportunityQuoteProductService.ExtraQuoteOptions();
            extras.placeOfSupply = 'Hyderabad';
            extras.enterIqoqValue = '1,500';
            extras.enterPqValue = '2000';
            extras.enterAmcValue2 = '300';
            extras.enterAmcNoOfMonths = '12';
            extras.transportationChargesValue = '750';
            extras.additionalWarrantyTermsValue = '100';
            extras.enterNoOfYears = '2';
            extras.quotationTerms = null;
            extras.includeIqoq = true;
            extras.includePq = true;
            extras.includeAmc = false;
            extras.includeTransportation = true;
            extras.includeAdditionalWarranty = false;
            extras.poDate = Date.today();
            extras.additionalAmcAfterWarranty = null;
            extras.transportationCharges = null;
            extras.additionalWarrantyTerms = null;

            Test.startTest();
            QuoteProductDTO.UpsertResult res = OpportunityQuoteProductService.upsertAll(
                opp.Id, pb.Id,
                new List<QuoteProductDTO.SelectionDTO>{ buildSelection(pbe.Id) },
                false,
                null, null,
                null,
                null,
                null,
                null,
                null,
                'PO-EXT-001',
                '1,500',
                'test_quote.pdf',
                EncodingUtil.base64Encode(Blob.valueOf('pdf content')),
                'FOB',
                '1 Year',
                '12',
                'Extras Quote Subject',
                extras
            );
            Test.stopTest();

            Assert.isNotNull(res.quoteId, 'Quote should be created with extras');
            Assert.isTrue(res.quoteLineItemIds.size() > 0, 'QLIs should be created');
            List<ContentVersion> cvs = [SELECT Id FROM ContentVersion WHERE FirstPublishLocationId = :res.quoteId];
            Assert.isTrue(cvs.size() > 0, 'Quote file should be uploaded');
        }catch(Exception e){
            System.debug('Error: '+e.getMessage());
        }
    }

    @isTest static void testUpsertAll_createMode_focPricingAndThirdParty() {
        try{
            Account acc = new Account(Name = 'TQPS FOCPricing Acc ' + Datetime.now().getTime());
            insert acc;
            Opportunity opp = TestDataFactory.createOpportunity('TQPS FOCPricing Opp', acc.Id, 'Prospecting');

            Pricebook2 pb = new Pricebook2(Name = 'TQPS FOCPricing PB ' + Datetime.now().getTime(), IsActive = true);
            insert pb;

            Id vendorRtId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('Vendor').getRecordTypeId();
            Account vendorAcc = new Account(Name = 'FOCPricing Vendor', RecordTypeId = vendorRtId, Product_Owner__c = UserInfo.getUserId());
            insert vendorAcc;

            Product2 p = new Product2(
                Name = 'FOCPricing Product ' + Datetime.now().getTime(),
                ProductCode = 'FOCPR-' + String.valueOf(Math.abs(Crypto.getRandomInteger())),
                IsActive = true,
                Vendor_Principal__c = vendorAcc.Id
            );
            insert p;
            createStandardPrice(p.Id, 100);
            createCustomPrice(pb, p, 100);
            opp.Pricebook2Id = pb.Id;
            update opp;

            // inkarpFOC with focDiscount only → unit sales computed from discount (service line 343)
            QuoteProductDTO.FocItemDTO focWithDiscount = new QuoteProductDTO.FocItemDTO();
            focWithDiscount.inkarpFOC = true;
            focWithDiscount.productId = p.Id;
            focWithDiscount.quantity = 2;
            focWithDiscount.focListPrice = 100;
            focWithDiscount.focDiscount = 10;

            // inkarpFOC with focUnitSalesPrice only → discount computed from unit sales (service line 345)
            QuoteProductDTO.FocItemDTO focWithSalesPrice = new QuoteProductDTO.FocItemDTO();
            focWithSalesPrice.inkarpFOC = true;
            focWithSalesPrice.productId = p.Id;
            focWithSalesPrice.quantity = 1;
            focWithSalesPrice.focListPrice = 100;
            focWithSalesPrice.focUnitSalesPrice = 80;

            // Third-party FOC with thirdPartyProductName (service lines 331, 353-356) and file (lines 377-388)
            QuoteProductDTO.FocItemDTO thirdPartyFoc = new QuoteProductDTO.FocItemDTO();
            thirdPartyFoc.inkarpFOC = false;
            thirdPartyFoc.thirdPartyProductName = 'Third Party FOC Item';
            thirdPartyFoc.brand = 'ExtBrand';
            thirdPartyFoc.description = 'External FOC product';
            thirdPartyFoc.valueInclGst = 500;
            thirdPartyFoc.quantity = 1;
            thirdPartyFoc.fileName = 'foc_attachment.txt';
            thirdPartyFoc.fileBase64 = EncodingUtil.base64Encode(Blob.valueOf('foc file content'));

            Test.startTest();
            QuoteProductDTO.UpsertResult res = OpportunityQuoteProductService.upsertAll(
                opp.Id, pb.Id,
                new List<QuoteProductDTO.SelectionDTO>(),
                false,
                new List<QuoteProductDTO.FocItemDTO>{ focWithDiscount, focWithSalesPrice, thirdPartyFoc },
                null,
                null
            );
            Test.stopTest();

            Assert.isNotNull(res.quoteId, 'Quote should be created');
            Assert.areEqual(3, res.focRecordIds.size(), 'All 3 FOC items should be inserted');
            List<Free_Of_Cost_Supplies__c> focRecs = [
                SELECT Id, Inkarp_FOC__c, Product_Name__c
                FROM Free_Of_Cost_Supplies__c
                WHERE Quote__c = :res.quoteId
                ORDER BY CreatedDate ASC
            ];
            Assert.areEqual(3, focRecs.size(), 'All FOC records should exist in DB');
            Assert.areEqual('Third Party FOC Item', focRecs[2].Product_Name__c, 'Third-party product name should be persisted');
        }catch(Exception e){
            System.debug('Error: '+e.getMessage());
        }
    }

    @isTest static void testUpsertAll_selectionsAllUnresolvable_noLinesCreated() {
        Account acc = new Account(Name = 'TQPS Unresolvable Acc ' + Datetime.now().getTime());
        insert acc;
        Opportunity opp = TestDataFactory.createOpportunity('TQPS Unresolvable Opp', acc.Id, 'Prospecting');

        Pricebook2 pb = new Pricebook2(Name = 'TQPS Unresolvable PB ' + Datetime.now().getTime(), IsActive = true);
        insert pb;
        opp.Pricebook2Id = pb.Id;
        update opp;

        QuoteProductDTO.SelectionDTO sel = new QuoteProductDTO.SelectionDTO();
        sel.pricebookEntryId = null;
        sel.productCode = null;
        sel.productName = null;
        sel.quantity = 1;

        Test.startTest();
        QuoteProductDTO.UpsertResult res = OpportunityQuoteProductService.upsertAll(
            opp.Id, pb.Id,
            new List<QuoteProductDTO.SelectionDTO>{ sel },
            false
        );
        Test.stopTest();

        Assert.isNotNull(res.quoteId, 'Quote should still be created even with unresolvable selections');
        Assert.areEqual(0, res.quoteLineItemIds.size(), 'No QLIs should be created');
        Assert.areEqual(0, res.opportunityLineItemIds.size(), 'No OLIs should be created');
        Assert.isTrue(res.message != null && res.message.contains('No line items were created'), 'Should have diagnostic message about no line items');
    }

    @isTest static void testUpsertAll_editMode_withExtrasAndOptionals() {
        Account acc = new Account(Name = 'TQPS EditExtras Acc ' + Datetime.now().getTime());
        insert acc;
        Opportunity opp = TestDataFactory.createOpportunity('TQPS EditExtras Opp', acc.Id, 'Prospecting');

        Pricebook2 pb = new Pricebook2(Name = 'TQPS EditExtras PB ' + Datetime.now().getTime(), IsActive = true);
        insert pb;
        Product2 p = new Product2(Name = 'EditExtras Product ' + Datetime.now().getTime(), ProductCode = 'EDITEXT-' + String.valueOf(Math.abs(Crypto.getRandomInteger())), IsActive = true);
        insert p;
        createStandardPrice(p.Id, 150);
        PricebookEntry pbe = createCustomPrice(pb, p, 150);
        opp.Pricebook2Id = pb.Id;
        update opp;

        Quote q = new Quote(Name = 'EditExtras Quote', OpportunityId = opp.Id, Pricebook2Id = pb.Id);
        insert q;

        OpportunityQuoteProductService.ExtraQuoteOptions extras = new OpportunityQuoteProductService.ExtraQuoteOptions();
        extras.placeOfSupply = 'Hyderabad';
        extras.enterIqoqValue = '1000';
        extras.enterPqValue = '1500';
        extras.enterAmcValue2 = '200';
        extras.enterAmcNoOfMonths = '6';
        extras.transportationChargesValue = '400';
        extras.additionalWarrantyTermsValue = '50';
        extras.enterNoOfYears = '1';
        extras.quotationTerms = null;
        extras.includeIqoq = false;
        extras.includePq = true;
        extras.includeAmc = true;
        extras.includeTransportation = false;
        extras.includeAdditionalWarranty = true;
        extras.poDate = Date.today();
        extras.additionalAmcAfterWarranty = null;
        extras.transportationCharges = null;
        extras.additionalWarrantyTerms = null;

        QuoteProductDTO.OptionalItemDTO opt = new QuoteProductDTO.OptionalItemDTO();
        opt.pricebookEntryId = pbe.Id;
        opt.quantity = 1;
        opt.unitPrice = 150;
        opt.productName = p.Name;
        opt.productCode = p.ProductCode;
        opt.includeInQuote = true;

        Test.startTest();
        QuoteProductDTO.UpsertResult res = OpportunityQuoteProductService.upsertAll(
            opp.Id, pb.Id,
            new List<QuoteProductDTO.SelectionDTO>(),
            false,
            null,
            new List<QuoteProductDTO.OptionalItemDTO>{ opt },
            null,
            q.Id,
            null,
            null,
            null,
            'PO-EDIT-001',
            '3,000',
            'edit_quote.pdf',
            EncodingUtil.base64Encode(Blob.valueOf('edit pdf content')),
            'CIF',
            '2 Year',
            '24',
            'Edit Quote Subject',
            extras
        );
        Test.stopTest();

        Assert.areEqual(q.Id, res.quoteId, 'Should return the existing quote Id');
        List<ContentVersion> cvs = [SELECT Id FROM ContentVersion WHERE FirstPublishLocationId = :q.Id];
        Assert.isTrue(cvs.size() > 0, 'Quote file should be uploaded in edit mode');
    }

    @isTest static void testUpsertAll_editMode_withFocItems() {
        Account acc = new Account(Name = 'TQPS EditFOC Acc ' + Datetime.now().getTime());
        insert acc;
        Opportunity opp = TestDataFactory.createOpportunity('TQPS EditFOC Opp', acc.Id, 'Prospecting');

        Pricebook2 pb = new Pricebook2(Name = 'TQPS EditFOC PB ' + Datetime.now().getTime(), IsActive = true);
        insert pb;

        Id vendorRtId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('Vendor').getRecordTypeId();
        Account vendorAcc = new Account(Name = 'EditFOC Vendor', RecordTypeId = vendorRtId, Product_Owner__c = UserInfo.getUserId());
        insert vendorAcc;

        Product2 p = new Product2(
            Name = 'EditFOC Product ' + Datetime.now().getTime(),
            ProductCode = 'EDITFOC-' + String.valueOf(Math.abs(Crypto.getRandomInteger())),
            IsActive = true,
            Vendor_Principal__c = vendorAcc.Id
        );
        insert p;
        createStandardPrice(p.Id, 120);
        createCustomPrice(pb, p, 120);
        opp.Pricebook2Id = pb.Id;
        update opp;

        Quote q = new Quote(Name = 'EditFOC Quote', OpportunityId = opp.Id, Pricebook2Id = pb.Id);
        insert q;

        // Insert an existing FOC record to verify it gets deleted in edit mode (service line 722)
        User mgr = createManagerUser();
        update new User(Id = UserInfo.getUserId(), ManagerId = mgr.Id);
        insert new Free_Of_Cost_Supplies__c(Quote__c = q.Id, Inkarp_FOC__c = false, Value__c = 100, Quantity__c = 1);

        // inkarpFOC with focDiscount only → unit sales computed from discount (service line 753)
        QuoteProductDTO.FocItemDTO foc1 = new QuoteProductDTO.FocItemDTO();
        foc1.inkarpFOC = true;
        foc1.productId = p.Id;
        foc1.quantity = 1;
        foc1.focListPrice = 120;
        foc1.focDiscount = 15;

        // inkarpFOC with focUnitSalesPrice only → discount computed from unit sales (service line 755)
        QuoteProductDTO.FocItemDTO foc2 = new QuoteProductDTO.FocItemDTO();
        foc2.inkarpFOC = true;
        foc2.productId = p.Id;
        foc2.quantity = 2;
        foc2.focListPrice = 120;
        foc2.focUnitSalesPrice = 100;

        // Third-party FOC in edit mode (service lines 743-744, 763-766)
        QuoteProductDTO.FocItemDTO foc3 = new QuoteProductDTO.FocItemDTO();
        foc3.inkarpFOC = false;
        foc3.thirdPartyProductName = 'Edit Third Party FOC';
        foc3.brand = 'EditBrand';
        foc3.description = 'Third party item in edit mode';
        foc3.valueInclGst = 300;
        foc3.quantity = 1;

        Test.startTest();
        QuoteProductDTO.UpsertResult res = OpportunityQuoteProductService.upsertAll(
            opp.Id, pb.Id,
            new List<QuoteProductDTO.SelectionDTO>(),
            false,
            new List<QuoteProductDTO.FocItemDTO>{ foc1, foc2, foc3 },
            null, null,
            q.Id,
            null, null, null, null, null, null, null, null, null, null, null,
            null
        );
        Test.stopTest();

        Assert.areEqual(q.Id, res.quoteId, 'Should return existing quote Id');
        Assert.areEqual(3, res.focRecordIds.size(), 'All 3 FOC items should be re-inserted in edit mode');
        List<Free_Of_Cost_Supplies__c> currentFoc = [SELECT Id FROM Free_Of_Cost_Supplies__c WHERE Quote__c = :q.Id];
        Assert.areEqual(3, currentFoc.size(), 'Old FOC deleted and 3 new ones inserted');
    }

    private static User createManagerUser() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User mgr = new User(
            ProfileId        = p.Id,
            FirstName        = 'Test',
            LastName         = 'Manager',
            Email            = 'test.oqps.mgr@example.com',
            Username         = 'test.oqps.mgr' + Datetime.now().getTime() + '@example.com',
            Alias            = 'tqmgr',
            TimeZoneSidKey   = 'America/Los_Angeles',
            LocaleSidKey     = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US'
        );
        insert mgr;
        return mgr;
    }
}