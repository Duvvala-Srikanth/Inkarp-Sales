public with sharing class CreateSalesOrderCtrl {

    public class SalesOrderInput {
        @AuraEnabled public Id     accountId;
        @AuraEnabled public Id     quoteId;
        @AuraEnabled public Date   expectedDeliveryDate;
    }

    public class SalesOrderResult {
        @AuraEnabled public Id     orderId;
        @AuraEnabled public String error;

        public SalesOrderResult(Id oid) {
            this.orderId = oid;
        }
        public SalesOrderResult(String err) {
            this.error = err;
        }
    }

    /**
     * Creates a Sales Order with:
     *  - Status = 'Sales Order Setup' (initial picklist value)
     *  - EffectiveDate = Today
     *  - Pricebook2Id = Standard Price Book (required by platform)
     *  - AccountId, QuoteId, Order_To__c, Multi_Brand_SO__c, Expected_Delivery_Date__c from user input
     */
    @AuraEnabled
    public static SalesOrderResult createSalesOrder(
        Id      accountId,
        Id      quoteId,
        String  saleOrder,
        Boolean multiBrandSO,
        Date    expectedDeliveryDate
    ) {
        try {
            if (accountId == null) {
                return new SalesOrderResult('Account is required.');
            }

            // Resolve standard pricebook — required field on Order
            Id pbId = getStandardPricebook();
            if (pbId == null) {
                return new SalesOrderResult('No active Standard Price Book found in this org.');
            }

            Order o = new Order(
                AccountId                 = accountId,
                Status                    = 'Sales Order Setup',
                EffectiveDate             = Date.today(),
                Pricebook2Id              = pbId,
                QuoteId                   = quoteId,
                Sale_Order__c             = saleOrder,
                Multi_Brand_SO__c         = (multiBrandSO == true),
                Expected_Delivery_Date__c = expectedDeliveryDate
            );

            insert o;
            return new SalesOrderResult(o.Id);

        } catch (DmlException e) {
            return new SalesOrderResult(e.getDmlMessage(0));
        } catch (Exception e) {
            return new SalesOrderResult(e.getMessage());
        }
    }

    @AuraEnabled(cacheable=true)
    public static List<QuoteWrapper> searchQuotes(String searchTerm) {
        String term = String.isBlank(searchTerm) ? '' : '%' + searchTerm.trim() + '%';
        List<QuoteWrapper> results = new List<QuoteWrapper>();
        for (Quote q : [
            SELECT Id, Name, QuoteNumber, Account.Name
            FROM   Quote
            WHERE  (Name LIKE :term OR QuoteNumber LIKE :term)
            AND    Status = 'Accepted'
            ORDER BY CreatedDate DESC
            LIMIT  20
        ]) {
            results.add(new QuoteWrapper(q));
        }
        return results;
    }

    public class QuoteWrapper {
        @AuraEnabled public Id     id;
        @AuraEnabled public String quoteNumber;
        @AuraEnabled public String name;
        @AuraEnabled public String accountName;
        public QuoteWrapper(Quote q) {
            this.id          = q.Id;
            this.quoteNumber = q.QuoteNumber;
            this.name        = q.Name;
            this.accountName = q.Account?.Name;
        }
    }

    private static Id getStandardPricebook() {
        // Test context: use Test.getStandardPricebookId()
        if (Test.isRunningTest()) {
            return Test.getStandardPricebookId();
        }
        List<Pricebook2> pbs = [
            SELECT Id FROM Pricebook2
            WHERE IsStandard = true AND IsActive = true
            LIMIT 1
        ];
        return pbs.isEmpty() ? null : pbs[0].Id;
    }
}