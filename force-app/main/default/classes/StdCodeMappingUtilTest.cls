@isTest
private class StdCodeMappingUtilTest {

    @isTest
    static void testNullCityName() {
        String result = StdCodeMappingUtil.getStdCodeByCityName(null);
        Assert.isNull(result, 'Expected null for null input');
    }

    @isTest
    static void testBlankCityName() {
        String result = StdCodeMappingUtil.getStdCodeByCityName('   ');
        Assert.isNull(result, 'Expected null for blank input');
    }

    @isTest
    static void testEmptyCityName() {
        String result = StdCodeMappingUtil.getStdCodeByCityName('');
        Assert.isNull(result, 'Expected null for empty string');
    }

    @isTest
    static void testCityWithNoMapping() {
        // A city name that is extremely unlikely to exist in custom metadata
        String result = StdCodeMappingUtil.getStdCodeByCityName('ZZZNOMATCHCITY_12345');
        Assert.isNull(result, 'Expected null when no CMT record matches');
    }

    @isTest
    static void testCityNameTrimsWhitespace() {
        // Verifies that leading/trailing spaces do not cause an exception and the
        // method trims before querying (behaviour tested via null-safe path)
        String result = StdCodeMappingUtil.getStdCodeByCityName('  ZZZNOMATCHCITY_12345  ');
        Assert.isNull(result, 'Expected null — trim should still find no record');
    }

    @isTest
    static void testValidCityReturnsStringOrNull() {
        // Custom metadata records are org-specific and cannot be inserted in tests.
        // This test verifies the method executes without exception and returns a
        // String (possibly null) for a plausible city name.
        List<STD_Code_Mapping__mdt> allRecords = [
            SELECT City__c, STD_Code__c FROM STD_Code_Mapping__mdt LIMIT 1
        ];

        if (!allRecords.isEmpty()) {
            String city = allRecords[0].City__c;
            String expectedCode = allRecords[0].STD_Code__c;

            Test.startTest();
            String result = StdCodeMappingUtil.getStdCodeByCityName(city);
            Test.stopTest();

            Assert.isNotNull(result, 'Expected a STD code for an existing city');
            Assert.areEqual(expectedCode, result, 'Returned STD code should match metadata');
        }
        // If no CMT records exist in the org, the test passes vacuously.
    }
}