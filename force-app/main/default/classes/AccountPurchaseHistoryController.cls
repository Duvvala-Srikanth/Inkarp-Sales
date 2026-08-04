/**
 * AccountPurchaseHistoryController: returns purchase history for an Account
 * Follows KAN-147 acceptance criteria.
 */
public with sharing class AccountPurchaseHistoryController {
    /**
     * Wrapper DTO for purchase history row
     */
    public class PurchaseHistoryItem {
        @AuraEnabled public String productName;
        @AuraEnabled public String brand;
        @AuraEnabled public Date purchaseDate;
        @AuraEnabled public Decimal quantity;

        public PurchaseHistoryItem(String productName, String brand, Date purchaseDate, Decimal quantity) {
            this.productName = productName;
            this.brand = brand;
            this.purchaseDate = purchaseDate;
            this.quantity = quantity;
        }
    }

    /**
     * Get purchase history (Closed Won OpportunityLineItems) for an Account.
     * - Orders by most recent Opportunity Close Date
     * - Limited to 100 records
     * - Uses Product2.Family as Brand fallback (Brand__c not present)
     */
    @AuraEnabled(cacheable=true)
    public static List<PurchaseHistoryItem> getPurchaseHistory(Id accountId) {
        List<PurchaseHistoryItem> listResults = new List<PurchaseHistoryItem>();
        if (accountId == null) {
            return listResults;
        }

        for (OpportunityLineItem oli : [
            SELECT Product2.Name,
                   Product2.Family,
                   Quantity,
                   Opportunity.CloseDate
            FROM OpportunityLineItem
            WHERE Opportunity.AccountId = :accountId
              AND Opportunity.StageName = 'Closed Won'
              AND Product2Id != null
            WITH SECURITY_ENFORCED
            ORDER BY Opportunity.CloseDate DESC
            LIMIT 100
        ]) {
            String strBrand = (oli.Product2 != null && oli.Product2.Family != null) ? oli.Product2.Family : '—';
            String strProductName = (oli.Product2 != null && oli.Product2.Name != null) ? oli.Product2.Name : '—';
            listResults.add(new PurchaseHistoryItem(
                strProductName,
                strBrand,
                oli.Opportunity.CloseDate,
                oli.Quantity
            ));
        }

        return listResults;
    }
}