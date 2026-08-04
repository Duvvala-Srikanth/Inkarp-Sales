public with sharing class StdCodeMappingUtil {
    /**
     * Returns the STD code mapped to the given city name.
     * Note: WITH USER_MODE / SECURITY_ENFORCED is not applicable to custom metadata.
     */
    @AuraEnabled
    public static String getStdCodeByCityName(String cityName) {
        if (String.isBlank(cityName)) {
            return null;
        }

        List<STD_Code_Mapping__mdt> records = [
            SELECT STD_Code__c
            FROM STD_Code_Mapping__mdt
            WHERE City__c = :cityName.trim()
            ORDER BY STD_Code__c ASC
            LIMIT 1
        ];

        return records.isEmpty() ? null : records[0].STD_Code__c;
    }
}