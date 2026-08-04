/**
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 * Class Name      : ExtractVendorNamesForFlowTest
 * Author          : <Siva Prasad>
 * Created Date    : Jul 10, 2026
 * Last Modified By: <Siva Prasad>
 * Last Modified On: Jul 10, 2026
 * Description     : This class implements for......
 *  
 * Change History  :
 *  Date          │   Author     │   Change
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 *  Jul 10, 2026  │ <Siva Prasad>   │ Initial version
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 */

@IsTest
private class ExtractVendorNamesForFlowTest {

    @IsTest
    static void testSingleVendor() {
        ExtractVendorNamesForFlow.Request requestItem =
            new ExtractVendorNamesForFlow.Request();

        requestItem.relatedVendorsJson =
            '[{"vendorAccountId":"0015j00001egkYYAAY",' +
            '"vendorName":"Heidolph Scientific",' +
            '"productNames":[]}]';

        Test.startTest();

        List<ExtractVendorNamesForFlow.Response> responses =
            ExtractVendorNamesForFlow.extractVendorNames(
                new List<ExtractVendorNamesForFlow.Request>{
                    requestItem
                }
            );

        Test.stopTest();

        System.assertEquals(1, responses.size());
        System.assertEquals(
            'Heidolph Scientific',
            responses[0].principalNames
        );
    }

    @IsTest
    static void testMultipleVendors() {
        ExtractVendorNamesForFlow.Request requestItem =
            new ExtractVendorNamesForFlow.Request();

        requestItem.relatedVendorsJson =
            '[{"vendorAccountId":"001J400000JhFB0IAN",' +
            '"vendorName":"DLAB",' +
            '"productNames":[]},' +
            '{"vendorAccountId":"0015j00001egkYTAAY",' +
            '"vendorName":"Being",' +
            '"productNames":["Rotary Evaporator"]},' +
            '{"vendorAccountId":"001J400000NIG6YIAX",' +
            '"vendorName":"Local Vendor",' +
            '"productNames":[]}]';

        Test.startTest();

        List<ExtractVendorNamesForFlow.Response> responses =
            ExtractVendorNamesForFlow.extractVendorNames(
                new List<ExtractVendorNamesForFlow.Request>{
                    requestItem
                }
            );

        Test.stopTest();

        System.assertEquals(1, responses.size());
        System.assertEquals(
            'DLAB, Being, Local Vendor',
            responses[0].principalNames
        );
    }

    @IsTest
    static void testDuplicateVendorNamesRemoved() {
        ExtractVendorNamesForFlow.Request requestItem =
            new ExtractVendorNamesForFlow.Request();

        requestItem.relatedVendorsJson =
            '[{"vendorName":"Being","productNames":[]},' +
            '{"vendorName":"Being","productNames":[]},' +
            '{"vendorName":"DLAB","productNames":[]}]';

        Test.startTest();

        List<ExtractVendorNamesForFlow.Response> responses =
            ExtractVendorNamesForFlow.extractVendorNames(
                new List<ExtractVendorNamesForFlow.Request>{
                    requestItem
                }
            );

        Test.stopTest();

        System.assertEquals(1, responses.size());
        System.assertEquals(
            'Being, DLAB',
            responses[0].principalNames
        );
    }

    @IsTest
    static void testBlankJson() {
        ExtractVendorNamesForFlow.Request requestItem =
            new ExtractVendorNamesForFlow.Request();

        requestItem.relatedVendorsJson = null;

        Test.startTest();

        List<ExtractVendorNamesForFlow.Response> responses =
            ExtractVendorNamesForFlow.extractVendorNames(
                new List<ExtractVendorNamesForFlow.Request>{
                    requestItem
                }
            );

        Test.stopTest();

        System.assertEquals(1, responses.size());
        System.assertEquals(
            null,
            responses[0].principalNames
        );
    }

    @IsTest
    static void testInvalidJson() {
        ExtractVendorNamesForFlow.Request requestItem =
            new ExtractVendorNamesForFlow.Request();

        requestItem.relatedVendorsJson = 'Invalid JSON';

        Test.startTest();

        List<ExtractVendorNamesForFlow.Response> responses =
            ExtractVendorNamesForFlow.extractVendorNames(
                new List<ExtractVendorNamesForFlow.Request>{
                    requestItem
                }
            );

        Test.stopTest();

        System.assertEquals(1, responses.size());
        System.assertEquals(
            null,
            responses[0].principalNames
        );
    }

    @IsTest
    static void testMissingAndBlankVendorNames() {
        ExtractVendorNamesForFlow.Request requestItem =
            new ExtractVendorNamesForFlow.Request();

        requestItem.relatedVendorsJson =
            '[{"vendorName":"","productNames":[]},' +
            '{"productNames":[]},' +
            '{"vendorName":"  Hitachi  ","productNames":[]}]';

        Test.startTest();

        List<ExtractVendorNamesForFlow.Response> responses =
            ExtractVendorNamesForFlow.extractVendorNames(
                new List<ExtractVendorNamesForFlow.Request>{
                    requestItem
                }
            );

        Test.stopTest();

        System.assertEquals(1, responses.size());
        System.assertEquals(
            'Hitachi',
            responses[0].principalNames
        );
    }

    @IsTest
    static void testMultipleRequests() {
        ExtractVendorNamesForFlow.Request requestOne =
            new ExtractVendorNamesForFlow.Request();

        requestOne.relatedVendorsJson =
            '[{"vendorName":"Heidolph Scientific"}]';

        ExtractVendorNamesForFlow.Request requestTwo =
            new ExtractVendorNamesForFlow.Request();

        requestTwo.relatedVendorsJson =
            '[{"vendorName":"Bruker"},' +
            '{"vendorName":"Hitachi"}]';

        Test.startTest();

        List<ExtractVendorNamesForFlow.Response> responses =
            ExtractVendorNamesForFlow.extractVendorNames(
                new List<ExtractVendorNamesForFlow.Request>{
                    requestOne,
                    requestTwo
                }
            );

        Test.stopTest();

        System.assertEquals(2, responses.size());
        System.assertEquals(
            'Heidolph Scientific',
            responses[0].principalNames
        );
        System.assertEquals(
            'Bruker, Hitachi',
            responses[1].principalNames
        );
    }
}