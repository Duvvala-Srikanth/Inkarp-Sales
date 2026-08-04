public with sharing class TaskTriggerHandler {

    public static void handle() {
        if (Trigger.isBefore && Trigger.isDelete) {
            preventSystemGeneratedTaskDeletion(Trigger.old);
        }
    }

    private static void preventSystemGeneratedTaskDeletion(List<Task> listTasks) {
        for (Task t : listTasks) {
            if (isSystemGenerated(t)) {
                t.addError('You cannot delete a system-generated task. Please mark it as Completed instead.');
            }
        }
    }

    private static Boolean isSystemGenerated(Task t) {
        return t.Subject != null && t.Subject.startsWith('[Auto]');
    }
}