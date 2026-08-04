trigger LeadTrigger on Lead (before insert, before update, after insert) {
    LeadTriggerHandler.handle();
}