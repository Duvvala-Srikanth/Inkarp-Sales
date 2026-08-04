trigger QuoteItemTrigger2 on QuoteLineItem (before insert, before update) {
    Set<Id> QuoteIds = new Set<Id>();
    for (QuoteLineItem item : Trigger.new) {
        if (item.QuoteId != null) {
            quoteIds .add(item.QuoteId);
        }
    }

    if (!quoteIds.isEmpty()) {
        Map<Id, Quote> orderMap = new Map<Id, Quote>(
            [SELECT Id, Exchange_Rate__c FROM Quote WHERE Id IN :quoteIds]
        );

        for (QuoteLineItem item : Trigger.new) {
            if (item.QuoteId != null && orderMap.containsKey(item.quoteId)) {
                item.Exchange_Rate__c = orderMap.get(item.QuoteId).Exchange_Rate__c;
            }
        }
    } 
}