public with sharing class LookupController {
    @AuraEnabled(cacheable=true)
    public static List<sObject> findRecords(String searchKey, String objectName, String fieldName) {
        String query = 'SELECT Id, ' + fieldName + ' FROM ' + objectName + ' WHERE ' + fieldName + ' LIKE \'%' + String.escapeSingleQuotes(searchKey) + '%\' LIMIT 10';
        return Database.query(query);
    }
}