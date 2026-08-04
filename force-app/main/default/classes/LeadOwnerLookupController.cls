public without sharing class LeadOwnerLookupController {

    @AuraEnabled(cacheable=true)
    public static List<OwnerResult> searchUsersAndQueues(String searchTerm) {
        List<OwnerResult> results = new List<OwnerResult>();

        if (String.isBlank(searchTerm) || searchTerm.length() < 2) {
            return results;
        }

        String likeStr = '%' + String.escapeSingleQuotes(searchTerm) + '%';

        for (User u : [
            SELECT Id, Name, IsActive 
            FROM User 
            WHERE Name LIKE :likeStr 
            ORDER BY Name 
            LIMIT 20
        ]) {
            if (u.IsActive) {
                results.add(new OwnerResult(u.Id, u.Name, 'User'));
            }
        }
        for (Group g : [
            SELECT Id, Name 
            FROM Group 
            WHERE Type = 'Queue'
            AND Id IN (
                SELECT QueueId 
                FROM QueueSobject 
                WHERE SobjectType = 'Lead'
            )
            AND Name LIKE :likeStr
            ORDER BY Name 
            LIMIT 10
        ]) {
            results.add(new OwnerResult(g.Id, g.Name, 'Queue'));
        }

        return results;
    }
	@AuraEnabled(cacheable=true)
	public static String getOwnerName(String ownerId) {
		if (ownerId.startsWith('005')) {
			return [SELECT Name FROM User WHERE Id = :ownerId LIMIT 1].Name;
		} else if (ownerId.startsWith('00G')) {
			return [SELECT Name FROM Group WHERE Id = :ownerId LIMIT 1].Name;
		}
		return null;
	}
    public class OwnerResult {
        @AuraEnabled public String id;
        @AuraEnabled public String name;
        @AuraEnabled public String type;

        public OwnerResult(String id, String name, String type) {
            this.id = id;
            this.name = name;
            this.type = type;
        }
    }
}