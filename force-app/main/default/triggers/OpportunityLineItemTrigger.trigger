trigger OpportunityLineItemTrigger on OpportunityLineItem (before insert,before update) {
    if(Trigger.isAfter){
        
    }else if(Trigger.isBefore){
        if(Trigger.isInsert){
            OpportunityLineItemTriggerHandler.validateQuantityOnInsert(Trigger.new);
        }else if(Trigger.isUpdate){
            OpportunityLineItemTriggerHandler.validateQuantityOnUpdate(Trigger.new,Trigger.oldMap);
        }
    }
}