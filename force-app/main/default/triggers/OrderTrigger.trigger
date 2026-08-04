trigger OrderTrigger on Order (before insert, before update, after insert, after update) {
    
    Triggle_Toggle__mdt cfg = Triggle_Toggle__mdt.getInstance('OrderTrigger');
    if (cfg == null || !cfg.Is_Active__c) return;


    // Before: Set exchange rate logic
    if (Trigger.isBefore) {
        for (Order o : Trigger.new) {
            if (o.CurrencyIsoCode == 'INR') {
                o.Exchange_Rate__c = 1;
            } else {
                if (o.Exchange_Rate__c == null) {
                    o.addError('Exchange Rate is required for non-INR orders.');
                }
            }
        }
    }

    // After: Copy exchange rate to related order items
    if (Trigger.isAfter) {
        List<OrderItem> itemsToUpdate = new List<OrderItem>();

        for (Order o : Trigger.new) {
            Order oldOrder = Trigger.isUpdate ? Trigger.oldMap.get(o.Id) : null;
            if (Trigger.isInsert || 
                (oldOrder != null && o.Exchange_Rate__c != oldOrder.Exchange_Rate__c) || (o.text__c != oldOrder.text__c)) {
                
                List<OrderItem> relatedItems = [
                    SELECT Id, Ex_Rate__c 
                    FROM OrderItem 
                    WHERE OrderId = :o.Id
                ];
                
                for (OrderItem item : relatedItems) {
                    item.Ex_Rate__c = o.Exchange_Rate__c;
                    itemsToUpdate.add(item);
                }
            }
        }

        if (!itemsToUpdate.isEmpty()) {
            update itemsToUpdate;
        }
    }
}