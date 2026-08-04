public without sharing class LeadOwnerUpdater {
    public static void updateOwners(List<Lead> leads) {
        try {
            update leads;
        } catch (Exception ex) {
            System.debug(LoggingLevel.ERROR, 'LeadOwnerUpdater failed: ' + ex.getMessage());
        }
    }
}