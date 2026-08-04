@isTest
private class LeadVendorLookupController_Test {

    @isTest static void testSaveAndGetExistingSelections() {
        // Create lead and vendor account
        Lead ld = new Lead(
            LastName='VendorLead',
            Company='VCo',
            Email='leadvendor@example.com',
            Purchase_Plan__c = 'Future (3-6 months)'
        );
        insert ld;

        Id vendorRecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName()
                                    .get('Vendor').getRecordTypeId();
        Account vendor = new Account(Name='Vendor A', RecordTypeId=vendorRecordTypeId);
        vendor.put('Product_Owner__c', UserInfo.getUserId());
        insert vendor;

        // Prepare selection JSON: one vendor with two products
        List<Object> selections = new List<Object>();
        Map<String, Object> sel = new Map<String, Object>();
        sel.put('vendorAccountId', String.valueOf(vendor.Id));
        sel.put('vendorName', vendor.Name);
        sel.put('productNames', new List<String>{ 'ProdX', 'ProdY' });
        selections.add(sel);

        String selectionsJson = JSON.serialize(selections);

        Test.startTest();
            // saveSelections creates Related_Vendor__c record(s)
            LeadVendorLookupController.saveSelections(ld.Id, selectionsJson);
        Test.stopTest();

        // Verify Related_Vendor__c inserted
        List<Related_Vendor__c> found = [SELECT Id, Account__c, Lead__c, Products_of_Interest__c
                                         FROM Related_Vendor__c WHERE Lead__c = :ld.Id];
        Assert.areEqual(1, found.size(), 'Expected one Related_Vendor__c inserted');
        Assert.areEqual(String.valueOf(vendor.Id), String.valueOf(found[0].Account__c));
        Assert.isTrue(found[0].Products_of_Interest__c.contains('ProdX'), 'Products CSV should contain ProdX');

        // Verify getExistingSelections returns the inserted record
        List<Related_Vendor__c> existing = LeadVendorLookupController.getExistingSelections(ld.Id);
        Assert.areEqual(1, existing.size(), 'getExistingSelections should return one record');

        // Remove the selection (empty list) to trigger deletion
        List<Object> emptyList = new List<Object>();
        String emptyJson = JSON.serialize(emptyList);
        LeadVendorLookupController.saveSelections(ld.Id, emptyJson);

        List<Related_Vendor__c> after = [SELECT Id FROM Related_Vendor__c WHERE Lead__c = :ld.Id];
        Assert.areEqual(0, after.size(), 'Related_Vendor__c should be deleted when selections cleared');
    }

    @isTest static void testGetAllVendors() {
        // Create vendor accounts
        Id vendorRecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName()
                                    .get('Vendor').getRecordTypeId();
        Account vendor1 = new Account(Name='Vendor Alpha', RecordTypeId=vendorRecordTypeId, BillingCity='Mumbai');
        vendor1.put('Product_Owner__c', UserInfo.getUserId());
        Account vendor2 = new Account(Name='Vendor Beta', RecordTypeId=vendorRecordTypeId, BillingCity='Delhi');
        vendor2.put('Product_Owner__c', UserInfo.getUserId());
        insert new List<Account>{ vendor1, vendor2 };

        Test.startTest();
            List<Account> vendors = LeadVendorLookupController.getAllVendors();
        Test.stopTest();

        Assert.isTrue(vendors.size() >= 2, 'Should return at least 2 vendor accounts');
        Assert.areEqual('Vendor Alpha', vendors[0].Name, 'Vendors should be ordered by Name');
    }

    @isTest static void testGetAllVendorProducts() {
        // Create a vendor account
        Id vendorRecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName()
                                    .get('Vendor').getRecordTypeId();
        Account vendor = new Account(Name='Product Vendor', RecordTypeId=vendorRecordTypeId);
        vendor.put('Product_Owner__c', UserInfo.getUserId());
        insert vendor;

        // Create active products with vendor principal
        Product2 prod1 = new Product2(Name='Product A', Vendor_Principal__c=vendor.Id, IsActive=true);
        Product2 prod2 = new Product2(Name='Product B', Vendor_Principal__c=vendor.Id, IsActive=true);
        Product2 prod3 = new Product2(Name='Inactive Product', Vendor_Principal__c=vendor.Id, IsActive=false);
        insert new List<Product2>{ prod1, prod2, prod3 };

        Test.startTest();
            List<Product2> products = LeadVendorLookupController.getAllVendorProducts();
        Test.stopTest();

        Assert.isTrue(products.size() >= 2, 'Should return at least 2 active products');
        for (Product2 p : products) {
            Assert.areEqual(true, p.IsActive, 'Only active products should be returned');
            Assert.areNotEqual(null, p.Vendor_Principal__c, 'Products should have vendor principal');
        }
    }

    @isTest static void testGetObjectNameFromRecordId() {
        // Create test records
        Lead ld = new Lead(LastName='TestLead', Company='TestCo', Email='testlead@example.com', Purchase_Plan__c = 'Future (3-6 months)');
        insert ld;

        Account acc = new Account(Name='TestAccount');
        insert acc;

        Test.startTest();
            String leadObjectName = LeadVendorLookupController.getObjectNameFromRecordId(ld.Id);
            String accountObjectName = LeadVendorLookupController.getObjectNameFromRecordId(acc.Id);
            String nullResult = LeadVendorLookupController.getObjectNameFromRecordId(null);
        Test.stopTest();

        Assert.areEqual('Lead', leadObjectName, 'Should return Lead for Lead ID');
        Assert.areEqual('Account', accountObjectName, 'Should return Account for Account ID');
        Assert.areEqual(null, nullResult, 'Should return null for null ID');
    }

    @isTest static void testGetExistingSelectionsForOpportunity() {
        // Create vendor account
        Id vendorRecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName()
                                    .get('Vendor').getRecordTypeId();
        Account vendor = new Account(Name='Vendor C', RecordTypeId=vendorRecordTypeId);
        vendor.put('Product_Owner__c', UserInfo.getUserId());
        insert vendor;

        // Create opportunity
        Account acc = new Account(Name='Test Account');
        insert acc;
        Opportunity opp = new Opportunity(
            Name='Test Opp',
            AccountId=acc.Id,
            StageName='Prospecting',
            CloseDate=Date.today().addDays(30)
        );
        insert opp;

        // Create Related_Vendor__c for Opportunity
        Related_Vendor__c rv = new Related_Vendor__c(
            Account__c=vendor.Id,
            Opportunity__c=opp.Id,
            Products_of_Interest__c='ProdA,ProdB'
        );
        insert rv;

        Test.startTest();
            List<Related_Vendor__c> existing = LeadVendorLookupController.getExistingSelections(opp.Id);
        Test.stopTest();

        Assert.areEqual(1, existing.size(), 'Should return one Related_Vendor__c for Opportunity');
        Assert.areEqual(vendor.Id, existing[0].Account__c, 'Should return correct vendor');
    }

    @isTest static void testGetExistingSelectionsWithNullId() {
        Test.startTest();
            List<Related_Vendor__c> existing = LeadVendorLookupController.getExistingSelections(null);
        Test.stopTest();

        Assert.areEqual(0, existing.size(), 'Should return empty list for null ID');
    }

    @isTest static void testSaveSelectionsWithNullLeadId() {
        String selectionsJson = '[]';

        Test.startTest();
            LeadVendorLookupController.saveSelections(null, selectionsJson);
        Test.stopTest();

        // Should complete without errors
        Assert.isTrue(true, 'Should handle null leadId gracefully');
    }

    @isTest static void testSaveSelectionsUpdateExisting() {
        // Create lead and vendor accounts
        Lead ld = new Lead(LastName='UpdateLead', Company='UCo', Email='updatelead@example.com', Purchase_Plan__c = 'Future (3-6 months)');
        insert ld;

        Id vendorRecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName()
                                    .get('Vendor').getRecordTypeId();
        Account vendor1 = new Account(Name='Vendor X', RecordTypeId=vendorRecordTypeId);
        vendor1.put('Product_Owner__c', UserInfo.getUserId());
        Account vendor2 = new Account(Name='Vendor Y', RecordTypeId=vendorRecordTypeId);
        vendor2.put('Product_Owner__c', UserInfo.getUserId());
        insert new List<Account>{ vendor1, vendor2 };

        // Initial insert with vendor1
        List<Object> selections1 = new List<Object>();
        Map<String, Object> sel1 = new Map<String, Object>();
        sel1.put('vendorAccountId', String.valueOf(vendor1.Id));
        sel1.put('vendorName', vendor1.Name);
        sel1.put('productNames', new List<String>{ 'ProdA' });
        selections1.add(sel1);
        String selectionsJson1 = JSON.serialize(selections1);
        LeadVendorLookupController.saveSelections(ld.Id, selectionsJson1);

        Test.startTest();
            // Update: change vendor1's products and add vendor2
            List<Object> selections2 = new List<Object>();
            Map<String, Object> sel1Updated = new Map<String, Object>();
            sel1Updated.put('vendorAccountId', String.valueOf(vendor1.Id));
            sel1Updated.put('vendorName', vendor1.Name);
            sel1Updated.put('productNames', new List<String>{ 'ProdB', 'ProdC' });
            selections2.add(sel1Updated);

            Map<String, Object> sel2New = new Map<String, Object>();
            sel2New.put('vendorAccountId', String.valueOf(vendor2.Id));
            sel2New.put('vendorName', vendor2.Name);
            sel2New.put('productNames', new List<String>{ 'ProdD' });
            selections2.add(sel2New);

            String selectionsJson2 = JSON.serialize(selections2);
            LeadVendorLookupController.saveSelections(ld.Id, selectionsJson2);
        Test.stopTest();

        List<Related_Vendor__c> result = [
            SELECT Id, Account__c, Products_of_Interest__c
            FROM Related_Vendor__c
            WHERE Lead__c = :ld.Id
            ORDER BY Account__r.Name
        ];

        Assert.areEqual(2, result.size(), 'Should have 2 Related_Vendor__c records');
        
        // Find vendor1's record (should be updated)
        Related_Vendor__c rv1 = null;
        Related_Vendor__c rv2 = null;
        for (Related_Vendor__c rv : result) {
            if (rv.Account__c == vendor1.Id) {
                rv1 = rv;
            } else if (rv.Account__c == vendor2.Id) {
                rv2 = rv;
            }
        }

        Assert.areNotEqual(null, rv1, 'Vendor1 record should exist');
        Assert.isTrue(rv1.Products_of_Interest__c.contains('ProdB'), 'Vendor1 products should be updated');
        Assert.areNotEqual(null, rv2, 'Vendor2 record should be inserted');
        Assert.isTrue(rv2.Products_of_Interest__c.contains('ProdD'), 'Vendor2 should have ProdD');
    }

    @isTest static void testSaveSelectionsWithEmptyProductList() {
        // Create lead and vendor
        Lead ld = new Lead(LastName='EmptyProdLead', Company='ECo', Email='emptyprodlead@example.com', Purchase_Plan__c = 'Future (3-6 months)');
        insert ld;

        Id vendorRecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName()
                                    .get('Vendor').getRecordTypeId();
        Account vendor = new Account(Name='Vendor Z', RecordTypeId=vendorRecordTypeId);
        vendor.put('Product_Owner__c', UserInfo.getUserId());
        insert vendor;

        // Save selection with empty product list
        List<Object> selections = new List<Object>();
        Map<String, Object> sel = new Map<String, Object>();
        sel.put('vendorAccountId', String.valueOf(vendor.Id));
        sel.put('vendorName', vendor.Name);
        sel.put('productNames', new List<String>());
        selections.add(sel);
        String selectionsJson = JSON.serialize(selections);

        Test.startTest();
            LeadVendorLookupController.saveSelections(ld.Id, selectionsJson);
        Test.stopTest();

        List<Related_Vendor__c> result = [
            SELECT Id, Products_of_Interest__c
            FROM Related_Vendor__c
            WHERE Lead__c = :ld.Id
        ];

        Assert.areEqual(1, result.size(), 'Should create one record');
        Assert.areEqual(null, result[0].Products_of_Interest__c, 'Products should be null when list is empty');
    }

    @isTest static void testSaveSelectionsForOpportunity() {
        // Create opportunity
        Account acc = new Account(Name='Test Account for Opp');
        insert acc;
        Opportunity opp = new Opportunity(
            Name='Test Opp Save',
            AccountId=acc.Id,
            StageName='Prospecting',
            CloseDate=Date.today().addDays(30)
        );
        insert opp;

        // Create vendor account
        Id vendorRecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName()
                                    .get('Vendor').getRecordTypeId();
        Account vendor = new Account(Name='Vendor Opp', RecordTypeId=vendorRecordTypeId);
        vendor.put('Product_Owner__c', UserInfo.getUserId());
        insert vendor;

        // Prepare selection JSON
        List<Object> selections = new List<Object>();
        Map<String, Object> sel = new Map<String, Object>();
        sel.put('vendorAccountId', String.valueOf(vendor.Id));
        sel.put('vendorName', vendor.Name);
        sel.put('productNames', new List<String>{ 'OppProd1', 'OppProd2' });
        selections.add(sel);
        String selectionsJson = JSON.serialize(selections);

        Test.startTest();
            // saveSelections with Opportunity ID
            LeadVendorLookupController.saveSelections(opp.Id, selectionsJson);
        Test.stopTest();

        // Verify Related_Vendor__c inserted with Opportunity__c populated
        List<Related_Vendor__c> found = [
            SELECT Id, Account__c, Lead__c, Opportunity__c, Products_of_Interest__c
            FROM Related_Vendor__c 
            WHERE Opportunity__c = :opp.Id
        ];
        Assert.areEqual(1, found.size(), 'Expected one Related_Vendor__c inserted for Opportunity');
        Assert.areEqual(String.valueOf(vendor.Id), String.valueOf(found[0].Account__c));
        Assert.areEqual(null, found[0].Lead__c, 'Lead__c should be null for Opportunity');
        Assert.areEqual(opp.Id, found[0].Opportunity__c, 'Opportunity__c should be populated');
        Assert.isTrue(found[0].Products_of_Interest__c.contains('OppProd1'), 'Products CSV should contain OppProd1');

        // Verify getExistingSelections returns the inserted record
        List<Related_Vendor__c> existing = LeadVendorLookupController.getExistingSelections(opp.Id);
        Assert.areEqual(1, existing.size(), 'getExistingSelections should return one record for Opportunity');
    }

    @isTest static void testSaveSelectionsUpdateExistingForOpportunity() {
        // Create opportunity
        Account acc = new Account(Name='Test Account Update Opp');
        insert acc;
        Opportunity opp = new Opportunity(
            Name='Update Opp Selections',
            AccountId=acc.Id,
            StageName='Prospecting',
            CloseDate=Date.today().addDays(30)
        );
        insert opp;

        // Create vendor accounts
        Id vendorRecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName()
                                    .get('Vendor').getRecordTypeId();
        Account vendor1 = new Account(Name='Vendor Opp X', RecordTypeId=vendorRecordTypeId);
        vendor1.put('Product_Owner__c', UserInfo.getUserId());
        Account vendor2 = new Account(Name='Vendor Opp Y', RecordTypeId=vendorRecordTypeId);
        vendor2.put('Product_Owner__c', UserInfo.getUserId());
        insert new List<Account>{ vendor1, vendor2 };

        // Initial insert with vendor1
        List<Object> selections1 = new List<Object>();
        Map<String, Object> sel1 = new Map<String, Object>();
        sel1.put('vendorAccountId', String.valueOf(vendor1.Id));
        sel1.put('vendorName', vendor1.Name);
        sel1.put('productNames', new List<String>{ 'OppProdA' });
        selections1.add(sel1);
        String selectionsJson1 = JSON.serialize(selections1);
        LeadVendorLookupController.saveSelections(opp.Id, selectionsJson1);

        Test.startTest();
            // Update: change vendor1's products and add vendor2
            List<Object> selections2 = new List<Object>();
            Map<String, Object> sel1Updated = new Map<String, Object>();
            sel1Updated.put('vendorAccountId', String.valueOf(vendor1.Id));
            sel1Updated.put('vendorName', vendor1.Name);
            sel1Updated.put('productNames', new List<String>{ 'OppProdB', 'OppProdC' });
            selections2.add(sel1Updated);

            Map<String, Object> sel2New = new Map<String, Object>();
            sel2New.put('vendorAccountId', String.valueOf(vendor2.Id));
            sel2New.put('vendorName', vendor2.Name);
            sel2New.put('productNames', new List<String>{ 'OppProdD' });
            selections2.add(sel2New);

            String selectionsJson2 = JSON.serialize(selections2);
            LeadVendorLookupController.saveSelections(opp.Id, selectionsJson2);
        Test.stopTest();

        List<Related_Vendor__c> result = [
            SELECT Id, Account__c, Opportunity__c, Products_of_Interest__c
            FROM Related_Vendor__c
            WHERE Opportunity__c = :opp.Id
            ORDER BY Account__r.Name
        ];

        Assert.areEqual(2, result.size(), 'Should have 2 Related_Vendor__c records for Opportunity');
        
        // Find vendor records
        Related_Vendor__c rv1 = null;
        Related_Vendor__c rv2 = null;
        for (Related_Vendor__c rv : result) {
            if (rv.Account__c == vendor1.Id) {
                rv1 = rv;
            } else if (rv.Account__c == vendor2.Id) {
                rv2 = rv;
            }
        }

        Assert.areNotEqual(null, rv1, 'Vendor1 record should exist for Opportunity');
        Assert.isTrue(rv1.Products_of_Interest__c.contains('OppProdB'), 'Vendor1 products should be updated');
        Assert.areNotEqual(null, rv2, 'Vendor2 record should be inserted for Opportunity');
        Assert.isTrue(rv2.Products_of_Interest__c.contains('OppProdD'), 'Vendor2 should have OppProdD');
    }

    @isTest static void testDeleteSelectionsForOpportunity() {
        // Create opportunity
        Account acc = new Account(Name='Test Account Delete Opp');
        insert acc;
        Opportunity opp = new Opportunity(
            Name='Delete Opp Selections',
            AccountId=acc.Id,
            StageName='Prospecting',
            CloseDate=Date.today().addDays(30)
        );
        insert opp;

        // Create vendor account
        Id vendorRecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName()
                                    .get('Vendor').getRecordTypeId();
        Account vendor = new Account(Name='Vendor Delete', RecordTypeId=vendorRecordTypeId);
        vendor.put('Product_Owner__c', UserInfo.getUserId());
        insert vendor;

        // Insert Related_Vendor__c for Opportunity
        Related_Vendor__c rv = new Related_Vendor__c(
            Account__c=vendor.Id,
            Opportunity__c=opp.Id,
            Products_of_Interest__c='DeleteProd1,DeleteProd2'
        );
        insert rv;

        // Verify it exists
        Assert.areEqual(1, [SELECT COUNT() FROM Related_Vendor__c WHERE Opportunity__c = :opp.Id]);

        Test.startTest();
            // Remove the selection (empty list) to trigger deletion
            List<Object> emptyList = new List<Object>();
            String emptyJson = JSON.serialize(emptyList);
            LeadVendorLookupController.saveSelections(opp.Id, emptyJson);
        Test.stopTest();

        List<Related_Vendor__c> after = [SELECT Id FROM Related_Vendor__c WHERE Opportunity__c = :opp.Id];
        Assert.areEqual(0, after.size(), 'Related_Vendor__c should be deleted for Opportunity when selections cleared');
    }
}