trigger QuoteTrigger on Quote (before insert, before update, after insert, after update) {

Triggle_Toggle__mdt cfg = Triggle_Toggle__mdt.getInstance('QuoteTrigger');
    if (cfg == null || !cfg.Is_Active__c) return;
    
 // Before: Set exchange rate logic
    if (Trigger.isBefore) {
        for (Quote Q : Trigger.new) {
            if (Q.CurrencyIsoCode == 'INR') {
                Q.Exchange_Rate__c = 1;
            } else {
                if (Q.Exchange_Rate__c == null) {
                    Q.addError(System.Label.Quote_Exchange_Rate_Error);
                }
            }
        }
    }

    // After: Copy exchange rate to related order items
    if (Trigger.isAfter) {
        List<QuoteLineItem> itemsToUpdate = new List<QuoteLineItem>();

        for (Quote Q : Trigger.new) {
            Quote oldOrder = Trigger.isUpdate ? Trigger.oldMap.get(Q.Id) : null;
            if (Trigger.isInsert || 
                (oldOrder != null && Q.Exchange_Rate__c != oldOrder.Exchange_Rate__c) || (Q.text__c != oldOrder.text__c)) {
                
                List<QuoteLineItem> relatedItems = [
                    SELECT Id, Exchange_Rate__c
                    FROM QuoteLineItem
                    WHERE QuoteId = :Q.Id
                ];
                
                for (QuoteLineItem item : relatedItems) {
                    item.Exchange_Rate__c = Q.Exchange_Rate__c ;
                    itemsToUpdate.add(item);
                }
            }
        }

        if (!itemsToUpdate.isEmpty()) {
            update itemsToUpdate;
        }
    } 
}