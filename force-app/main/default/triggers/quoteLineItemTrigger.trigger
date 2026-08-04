trigger quoteLineItemTrigger on QuoteLineItem (before insert,before update) {
	if(Trigger.isAfter){
        
    }else if(Trigger.isBefore){
        if(Trigger.isInsert){
            quoteLineItemTriggerHandler.validateQuantityOnInsert(Trigger.new);
        }else if(Trigger.isUpdate){
            quoteLineItemTriggerHandler.validateQuantityOnUpdate(Trigger.new,Trigger.oldMap);
        }
    }
}