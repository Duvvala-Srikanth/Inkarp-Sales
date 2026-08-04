trigger UpdatePrincipalNames on OrderItem (after insert, after update, after delete) {
    // Check if the trigger is disabled via custom setting
    TriggerSettings__c settings = TriggerSettings__c.getInstance();
    if (settings != null && settings.Disable_OrderItem_Trigger__c) {
        return;
    }

    Set<Id> orderIds = new Set<Id>();

    if (Trigger.isInsert || Trigger.isUpdate) {
        for (OrderItem oi : Trigger.new) {
            if (oi.OrderId != null) {
                orderIds.add(oi.OrderId);
            }
        }
    }

    if (Trigger.isDelete) {
        for (OrderItem oi : Trigger.old) {
            if (oi.OrderId != null) {
                orderIds.add(oi.OrderId);
            }
        }
    }

    if (orderIds.isEmpty()) return;

    List<Order> ordersToUpdate = [
        SELECT Id, 
               (SELECT Principal_Name__c FROM OrderItems) 
        FROM Order 
        WHERE Id IN :orderIds
    ];

    List<Order> updates = new List<Order>();

    for (Order ord : ordersToUpdate) {
        Set<String> principalNamesSet = new Set<String>();

        for (OrderItem oi : ord.OrderItems) {
            if (oi.Principal_Name__c != null) {
                principalNamesSet.add(oi.Principal_Name__c.trim());
            }
        }

        String joined = String.join(new List<String>(principalNamesSet), ', ');
        ord.All_Principals__c = joined;
        updates.add(ord);
    }

    if (!updates.isEmpty()) {
        update updates;
    }
}