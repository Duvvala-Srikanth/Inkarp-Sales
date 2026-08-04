trigger OrderItemTrigger2 on OrderItem (before insert, before update) {
    Set<Id> orderIds = new Set<Id>();
    for (OrderItem item : Trigger.new) {
        if (item.OrderId != null) {
            orderIds.add(item.OrderId);
        }
    }

    if (!orderIds.isEmpty()) {
        Map<Id, Order> orderMap = new Map<Id, Order>(
            [SELECT Id, Exchange_Rate__c FROM Order WHERE Id IN :orderIds]
        );

        for (OrderItem item : Trigger.new) {
            if (item.OrderId != null && orderMap.containsKey(item.OrderId)) {
                item.Ex_Rate__c = orderMap.get(item.OrderId).Exchange_Rate__c;
            }
        }
    }
}