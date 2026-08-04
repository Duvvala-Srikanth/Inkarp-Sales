/**
 * LeadAssignmentNotificationHandler
 *
 * Sends in-app (bell) and email notifications to the full recipient chain
 * when a Lead is assigned to a Sales User:
 *   - Sales User (new owner)
 *   - Branch Manager (owner's manager)
 *   - Sales Director (owner's manager's manager)
 *   - Product Manager (owner's Product_Manager__c lookup)
 *
 * NOTE: For in-app notifications to work, create a Custom Notification Type in Setup:
 * Setup -> Notification Builder -> Custom Notifications -> New
 * Label: Lead Assignment Notification | API Name: Lead_Assignment_Notification
 * Supported Channels: Desktop + Mobile
 */
public class LeadAssignmentNotificationHandler {

    private static final String NOTIF_TYPE_API_NAME = 'Lead_Assignment_Notification';
    private static final String BASE_URL            = Label.Base_URL;

    public static void handleLeadAssignment(List<Lead> newLeads, Map<Id, Lead> oldMap) {

        List<Lead> assignedLeads = new List<Lead>();
        for (Lead ld : newLeads) {
            Lead oldLd = (oldMap != null) ? oldMap.get(ld.Id) : null;
            Boolean ownerChanged   = (oldLd == null || oldLd.OwnerId != ld.OwnerId);
            Boolean ownerIsUser    = String.valueOf(ld.OwnerId).startsWith('005');
            if (ownerChanged && ownerIsUser) assignedLeads.add(ld);
        }
        if (assignedLeads.isEmpty()) return;

        Set<Id> ownerIds = new Set<Id>();
        for (Lead ld : assignedLeads) ownerIds.add(ld.OwnerId);

        Map<Id, User> userMap = new Map<Id, User>([
            SELECT Id, Name, Email, FirstName, LastName,
                   Manager.Id, Manager.Name, Manager.Email,
                   Manager.Manager.Id, Manager.Manager.Name, Manager.Manager.Email,
                   Product_Manager__c,
                   Product_Manager__r.Id, Product_Manager__r.Name, Product_Manager__r.Email
            FROM User WHERE Id IN :ownerIds
        ]);

        // Custom Notification Type
        List<CustomNotificationType> notifTypes = [
            SELECT Id FROM CustomNotificationType
            WHERE DeveloperName = :NOTIF_TYPE_API_NAME LIMIT 1
        ];
        String notifTypeId = notifTypes.isEmpty() ? null : notifTypes[0].Id;

        // Org-wide email address
        Id orgWideEmailId;
        List<OrgWideEmailAddress> oweList = [
            SELECT Id FROM OrgWideEmailAddress ORDER BY CreatedDate
        ];
        if (oweList.size() >= 2) orgWideEmailId = oweList[1].Id;

        List<Messaging.SingleEmailMessage> emails = new List<Messaging.SingleEmailMessage>();

        for (Lead ld : assignedLeads) {
            User owner = userMap.get(ld.OwnerId);
            if (owner == null) continue;

            String leadLink = BASE_URL + '/' + ld.Id;
            String leadName = String.isNotBlank(ld.FirstName)
                              ? ld.FirstName + ' ' + ld.LastName : ld.LastName;
            String ownerFullName = buildFullName(owner.FirstName, owner.LastName);

            // Build recipient sets
            Set<String> recipientIds = new Set<String>(); // in-app needs String Set
            Set<String> emailSet     = new Set<String>();

            // 1. Sales User
            addRecipient(String.valueOf(owner.Id), owner.Email, recipientIds, emailSet);

            // 2. Branch Manager
            if (owner.Manager != null && String.isNotBlank(owner.Manager.Email)) {
                addRecipient(String.valueOf(owner.Manager.Id), owner.Manager.Email,
                             recipientIds, emailSet);
            }

            // 3. Sales Director (manager's manager)
            if (owner.Manager != null && owner.Manager.Manager != null
                    && String.isNotBlank(owner.Manager.Manager.Email)) {
                addRecipient(String.valueOf(owner.Manager.Manager.Id),
                             owner.Manager.Manager.Email, recipientIds, emailSet);
            }

            // 4. Product Manager
            if (owner.Product_Manager__r != null
                    && String.isNotBlank(owner.Product_Manager__r.Email)) {
                addRecipient(String.valueOf(owner.Product_Manager__r.Id),
                             owner.Product_Manager__r.Email, recipientIds, emailSet);
            }

            // 5. Always CC admin(s) from Custom Label (comma- or semicolon-separated)
            for (String cc : getAlwaysCcSet()) {
                emailSet.add(cc);
            }

            // IN-APP NOTIFICATION
            if (notifTypeId != null && !recipientIds.isEmpty()) {
                try {
                    Messaging.CustomNotification notif = new Messaging.CustomNotification();
                    notif.setNotificationTypeId(notifTypeId);
                    notif.setTitle('Lead Assigned: ' + leadName);
                    notif.setBody(
                        ownerFullName + ' has been assigned "' + leadName + '". '
                        + 'Action required within 24 hours.'
                    );
                    notif.setTargetId(ld.Id);
                    notif.send(recipientIds);
                } catch (Exception ex) {
                    System.debug('In-app notif error: ' + ex.getMessage());
                }
            }

            // EMAIL NOTIFICATION
            if (!emailSet.isEmpty()) {
                Messaging.SingleEmailMessage msg = new Messaging.SingleEmailMessage();
                msg.setToAddresses(new List<String>(emailSet));
                msg.setSubject('Lead Assigned: ' + leadName + ' to ' + ownerFullName);
                msg.setHtmlBody(buildEmailBody(ld, owner, leadLink, leadName, ownerFullName));
                if (orgWideEmailId != null) msg.setOrgWideEmailAddressId(orgWideEmailId);
                emails.add(msg);
            }
        }

        if (!emails.isEmpty() && !Test.isRunningTest()) {
            try {
                Messaging.sendEmail(emails);
            } catch (Exception ex) {
                System.debug('Email send error: ' + ex.getMessage());
            }
        }
    }

    private static void addRecipient(String userId, String email,
                                     Set<String> userIds, Set<String> emails) {
        if (String.isNotBlank(userId)) userIds.add(userId);
        if (String.isNotBlank(email))  emails.add(email);
    }

    private static String buildFullName(String first, String last) {
        String n = '';
        if (String.isNotBlank(first)) n = first;
        if (String.isNotBlank(last))  n = (n == '' ? last : n + ' ' + last);
        return n == '' ? 'Sales User' : n;
    }

    private static String buildEmailBody(Lead ld, User owner, String leadLink,
                                         String leadName, String ownerFullName) {
        String managerName  = (owner.Manager != null) ? owner.Manager.Name : 'N/A';
        String directorName = (owner.Manager != null && owner.Manager.Manager != null)
                              ? owner.Manager.Manager.Name : 'N/A';
        String pmName       = (owner.Product_Manager__r != null)
                              ? owner.Product_Manager__r.Name : 'N/A';

        return '<html><body style="font-family:Arial,sans-serif;font-size:14px;color:#333;">'
            + '<h3 style="color:#1B5E20;">Lead Assignment Notification</h3>'
            + '<p>A lead has been assigned to <strong>' + ownerFullName + '</strong>.</p>'
            + '<table cellpadding="8" cellspacing="0" border="1" '
            + 'style="border-collapse:collapse;width:100%;max-width:580px;">'
            + row('#E8F5E9', 'Lead', '<a href="' + leadLink + '">' + leadName + '</a>')
            + row('#FFFFFF', 'Status', ld.Status)
            + row('#E8F5E9', 'Assigned To', ownerFullName)
            + row('#FFFFFF', 'Branch Manager', managerName)
            + row('#E8F5E9', 'Sales Director', directorName)
            + row('#FFFFFF', 'Product Manager', pmName)
            + row('#FFF9C4', 'SLA', '<strong>Action required within 24 hours</strong>')
            + '</table>'
            + '<br/><p style="color:#888;font-size:12px;">'
            + 'Automated notification from Inkarp Salesforce.</p>'
            + '</body></html>';
    }

    private static String row(String bg, String label, String val) {
        return '<tr style="background:' + bg + ';">'
             + '<td><strong>' + label + '</strong></td>'
             + '<td>' + val + '</td></tr>';
    }
    
    private static Set<String> getAlwaysCcSet() {
        Set<String> setEmails = new Set<String>();
        try {
            String raw = Label.Lead_Assignment_Always_CC;
            if (!String.isBlank(raw)) {
                for (String token : raw.split('[,;]')) {
                    String email = (token == null) ? null : token.trim();
                    if (!String.isBlank(email)) {
                        setEmails.add(email);
                    }
                }
            }
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN,
                'Lead_Assignment_Always_CC label not set or invalid: ' + e.getMessage());
        }
        return setEmails;
    }
}