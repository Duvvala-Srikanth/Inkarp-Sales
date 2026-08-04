public class DuplicateBlocker {

    // -----------------------
    // Accounts by normalized Name
    // -----------------------
    public static void blockAccounts(List<Account> newAccounts) {
        // Build candidate keys
        Set<String> nameKeys = new Set<String>();
        for (Account a : newAccounts) {
            String k = norm(a.Name);
            if (k != null) nameKeys.add(k);
        }
        if (nameKeys.isEmpty()) return;

        // Query only candidate names (selective; avoids huge row counts)
        Map<String, Id> existingByName = new Map<String, Id>();
        for (Account a : [
            SELECT Id, Name
            FROM Account
            WHERE Name IN :nameKeys
        ]) {
            String k = norm(a.Name);
            if (k != null) existingByName.put(k, a.Id);
        }

        // Block inserts that collide
        for (Account a : newAccounts) {
            String k = norm(a.Name);
            if (k != null && existingByName.containsKey(k)) {
                a.addError('An Account with this name already exists. Please select the existing Account during Lead Convert.');
            }
        }
    }

    // -----------------------
    // Contacts by Email; fallback: LastName+Phone
    // -----------------------
    public static void blockContacts(List<Contact> newContacts) {
        Set<String> emailKeys = new Set<String>();
        Set<String> lnPhoneKeys = new Set<String>();

        for (Contact c : newContacts) {
            if (c.Email != null) {
                String emailKey = norm(c.Email);
                if (emailKey != null) emailKeys.add(emailKey);
            } else {
                // Only consider fallback if LastName present
                String ln = norm(c.LastName);
                String ph = onlyDigits(c.Phone);
                if (ln != null && ph != null) {
                    lnPhoneKeys.add(ln + '|' + ph);
                }
            }
        }
        // Nothing to check
        if (emailKeys.isEmpty() && lnPhoneKeys.isEmpty()) return;

        // Exact email matches
        Map<String, Id> existingByEmail = new Map<String, Id>();
        if (!emailKeys.isEmpty()) {
            for (Contact c : [
                SELECT Id, Email
                FROM Contact
                WHERE Email IN :emailKeys
            ]) {
                String k = norm(c.Email);
                if (k != null) existingByEmail.put(k, c.Id);
            }
        }

        // Fallback: same LastName + same numeric Phone
        Map<String, Id> existingByLnPhone = new Map<String, Id>();
        if (!lnPhoneKeys.isEmpty()) {
            // Query likely candidates first (same LastName OR Phone length filter)
            // Then build exact composite key in Apex to avoid wide scans.
            List<Contact> candidates = [
                SELECT Id, LastName, Phone
                FROM Contact
                WHERE LastName IN :extractLastNames(lnPhoneKeys)
                AND Phone != null
            ];
            for (Contact cand : candidates) {
                String ln = norm(cand.LastName);
                String ph = onlyDigits(cand.Phone);
                if (ln != null && ph != null) {
                    String key = ln + '|' + ph;
                    existingByLnPhone.put(key, cand.Id);
                }
            }
        }

        // Block inserts that collide
        for (Contact c : newContacts) {
            if (c.Email != null) {
                String k = norm(c.Email);
                if (k != null && existingByEmail.containsKey(k)) {
                    c.addError('A Contact with this email already exists. Please select the existing Contact during Lead Convert.');
                }
            } else {
                String ln = norm(c.LastName);
                String ph = onlyDigits(c.Phone);
                if (ln != null && ph != null) {
                    String key = ln + '|' + ph;
                    if (existingByLnPhone.containsKey(key)) {
                        c.addError('A Contact with the same last name and phone already exists. Please select the existing Contact during Lead Convert.');
                    }
                }
            }
        }
    }

    // -----------------------
    // Helpers
    // -----------------------
    private static String norm(String s) {
        if (s == null) return null;
        String t = s.trim().toLowerCase();
        return t == '' ? null : t;
    }
    private static String onlyDigits(String s) {
        if (s == null) return null;
        String digits = s.replaceAll('[^0-9]', '');
        return digits == '' ? null : digits;
    }
    private static Set<String> extractLastNames(Set<String> lnPhoneKeys) {
        Set<String> lastNames = new Set<String>();
        for (String k : lnPhoneKeys) {
            // k = "<ln>|<phone>"
            Integer pipeIdx = k.indexOf('|');
            if (pipeIdx > 0) lastNames.add(k.substring(0, pipeIdx));
        }
        return lastNames;
    }
}