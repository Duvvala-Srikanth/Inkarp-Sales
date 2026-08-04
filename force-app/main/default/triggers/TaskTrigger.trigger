trigger TaskTrigger on Task (before delete) {
    TaskTriggerHandler.handle();
}