@isTest
private class TaskTriggerHandler_Test {

    @isTest static void testPreventDeleteSystemGenerated() {
        Task t = new Task(Subject='[Auto] Follow-up', OwnerId=UserInfo.getUserId(), Status='Not Started');
        insert t;

        Test.startTest();
        try {
            delete t;
            System.assert(false, 'Expected DmlException when deleting system-generated task');
        } catch (DmlException e) {
            // Verify error message contains our addError text
            System.assert(e.getMessage().contains('You cannot delete a system-generated task'), 'Unexpected error message: ' + e.getMessage());
            // Verify record still exists
            List<Task> q = [SELECT Id FROM Task WHERE Id = :t.Id];
            System.assertEquals(1, q.size(), 'System-generated task should not be deleted');
        }
        Test.stopTest();
    }

    @isTest static void testAllowDeleteNonSystemGenerated() {
        Task t = new Task(Subject='Manual Task', OwnerId=UserInfo.getUserId(), Status='Not Started');
        insert t;

        Test.startTest();
        delete t;
        Test.stopTest();

        List<Task> q = [SELECT Id FROM Task WHERE Id = :t.Id];
        System.assertEquals(0, q.size(), 'Non-system task should be deleted');
    }

    @isTest static void testBulkDeleteMixed() {
        List<Task> tasksToInsert = new List<Task>{
            new Task(Subject='[Auto] A1', OwnerId=UserInfo.getUserId(), Status='Not Started'),
            new Task(Subject='Manual 1', OwnerId=UserInfo.getUserId(), Status='Not Started'),
            new Task(Subject='[Auto] A2', OwnerId=UserInfo.getUserId(), Status='Not Started')
        };
        insert tasksToInsert;

        // Refresh list to have Ids and Subjects
        List<Task> insertedTasks = [SELECT Id, Subject FROM Task WHERE Id IN :tasksToInsert];

        Test.startTest();
        Database.DeleteResult[] results = Database.delete(insertedTasks, false);
        Test.stopTest();

        System.assertEquals(insertedTasks.size(), results.size(), 'Result size mismatch');

        for (Integer i = 0; i < results.size(); i++) {
            Task t = insertedTasks[i];
            Database.DeleteResult dr = results[i];
            if (t.Subject.startsWith('[Auto]')) {
                System.assert(!dr.isSuccess(), 'System-generated task delete should fail');
                System.assert(dr.getErrors().size() > 0, 'Expected error for failed delete');
                System.assert(dr.getErrors()[0].getMessage().contains('You cannot delete a system-generated task'), 'Unexpected error message: ' + dr.getErrors()[0].getMessage());
            } else {
                System.assert(dr.isSuccess(), 'Non-system task delete should succeed');
            }
        }

        // Verify surviving records: system-generated should remain, manual ones removed
        List<Task> remaining = [SELECT Id, Subject FROM Task WHERE Id IN :tasksToInsert];
        Set<String> subjects = new Set<String>();
        for (Task r : remaining) subjects.add(r.Subject);
        System.assert(subjects.contains('[Auto] A1') && subjects.contains('[Auto] A2') && !subjects.contains('Manual 1'),
            'Remaining tasks mismatch: ' + String.join(new List<String>(subjects), ','));
    }
}