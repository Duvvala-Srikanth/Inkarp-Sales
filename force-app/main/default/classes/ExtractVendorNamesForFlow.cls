/**
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 * Class Name      : ExtractVendorNamesForFlow
 * Author          : <YourName>
 * Created Date    : Jul 10, 2026
 * Last Modified By: <YourName>
 * Last Modified On: Jul 10, 2026
 * Description     : This class implements for......
 *  
 * Change History  :
 *  Date          │   Author     │   Change
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 *  Jul 10, 2026  │ <YourName>   │ Initial version
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 */

public without sharing class ExtractVendorNamesForFlow {

    public class Request {
        @InvocableVariable(
            required=true
            label='Related Vendors JSON'
        )
        public String relatedVendorsJson;
    }

    public class Response {
        @InvocableVariable(
            label='Principal Names'
        )
        public String principalNames;
    }

    @InvocableMethod(
        label='Extract Vendor Names'
        description='Extracts vendorName values from Related Vendors JSON'
    )
    public static List<Response> extractVendorNames(
        List<Request> requests
    ) {
        List<Response> responses = new List<Response>();

        for (Request requestItem : requests) {
            Response responseItem = new Response();

            responseItem.principalNames =
                getVendorNames(requestItem.relatedVendorsJson);

            responses.add(responseItem);
        }

        return responses;
    }

    private static String getVendorNames(String jsonText) {
        if (String.isBlank(jsonText)) {
            return null;
        }

        try {
            Object parsedJson = JSON.deserializeUntyped(jsonText);

            if (!(parsedJson instanceof List<Object>)) {
                return null;
            }

            List<Object> vendorRecords = (List<Object>) parsedJson;

            List<String> vendorNames = new List<String>();
            Set<String> addedNames = new Set<String>();

            for (Object vendorRecord : vendorRecords) {
                if (!(vendorRecord instanceof Map<String, Object>)) {
                    continue;
                }

                Map<String, Object> vendorMap =
                    (Map<String, Object>) vendorRecord;

                Object rawName = vendorMap.get('vendorName');

                if (rawName == null) {
                    continue;
                }

                String vendorName =
                    String.valueOf(rawName).trim();

                if (
                    String.isNotBlank(vendorName) &&
                    !addedNames.contains(vendorName)
                ) {
                    addedNames.add(vendorName);
                    vendorNames.add(vendorName);
                }
            }

            return vendorNames.isEmpty()
                ? null
                : String.join(vendorNames, ', ');

        } catch (Exception errorItem) {
            System.debug(
                LoggingLevel.ERROR,
                'Vendor JSON parsing failed: ' +
                errorItem.getMessage()
            );

            return null;
        }
    }
}