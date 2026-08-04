public with sharing class SalesOrderManagerService {

    // ─── DTOs ────────────────────────────────────────────────────────────────

    public class ApprovalStateDTO {
        @AuraEnabled public String commissionStatus;
        @AuraEnabled public String marginStatus;
        @AuraEnabled public List<String> focStatuses;
        @AuraEnabled public String currentUserProfile; // KAN-208 masking decision

        public ApprovalStateDTO(String cs, String ms, List<String> foc, String prof) {
            this.commissionStatus   = cs;
            this.marginStatus       = ms;
            this.focStatuses        = foc;
            this.currentUserProfile = prof;
        }
    }

    public class TabConfigDTO {
        @AuraEnabled public String  tabKey;
        @AuraEnabled public String  componentName;
        @AuraEnabled public String  statusValue;
        @AuraEnabled public String  label;
        @AuraEnabled public Integer displayOrder;
        @AuraEnabled public Boolean isActive;
        @AuraEnabled public String  iconName;
        @AuraEnabled public Boolean gateRequired;
    }

    public class FieldConfigDTO {
        @AuraEnabled public String                    tabKey;
        @AuraEnabled public String                    fieldApiName;
        @AuraEnabled public String                    label;
        @AuraEnabled public Integer                   displayOrder;
        @AuraEnabled public Boolean                   isActive;
        @AuraEnabled public Boolean                   isMandatory;
        @AuraEnabled public Boolean                   isReadOnly;
        @AuraEnabled public String                    fieldType;
        @AuraEnabled public String                    sectionGroup;
        @AuraEnabled public String                    objectName;
        @AuraEnabled public String                    visibilityConditionField;
        @AuraEnabled public String                    visibilityConditionValue;
        @AuraEnabled public String                    lockAfterStage;
        @AuraEnabled public List<String>              options;              // all active picklist values
        @AuraEnabled public String                    controllingFieldApiName; // set when dependent picklist
        @AuraEnabled public Map<String, List<String>> dependentOptionsMap;  // controllingValue → valid options
    }

    public class ColumnDTO {
        @AuraEnabled public String fieldApiName;
        @AuraEnabled public String label;
        public ColumnDTO(String fa, String lbl) {
            this.fieldApiName = fa;
            this.label        = lbl;
        }
    }

    // ─── Tab Config ──────────────────────────────────────────────────────────

    public static List<TabConfigDTO> getTabConfigs() {
        String soql = 'SELECT Tab_Key__c, Component_Name__c, Status_Value__c, Label__c, ' +
                      'Display_Order__c, Is_Active__c, Icon_Name__c, Gate_Required__c ' +
                      'FROM SO_Tab_Config__mdt WHERE Is_Active__c = true ORDER BY Display_Order__c ASC';
        List<SObject> rows = Database.query(soql);
        List<TabConfigDTO> dtos = new List<TabConfigDTO>();
        for (SObject row : rows) {
            TabConfigDTO dto = new TabConfigDTO();
            dto.tabKey        = (String)  row.get('Tab_Key__c');
            dto.componentName = (String)  row.get('Component_Name__c');
            dto.statusValue   = (String)  row.get('Status_Value__c');
            dto.label         = (String)  row.get('Label__c');
            // FIX: Display_Order__c is Decimal in CMDT
            Decimal rawOrder  = (Decimal) row.get('Display_Order__c');
            dto.displayOrder  = rawOrder != null ? rawOrder.intValue() : 0;
            dto.isActive      = (Boolean) row.get('Is_Active__c');
            dto.iconName      = (String)  row.get('Icon_Name__c');
            dto.gateRequired  = (Boolean) row.get('Gate_Required__c');
            dtos.add(dto);
        }
        return dtos;
    }

    // ─── Field Config ────────────────────────────────────────────────────────

    public static List<FieldConfigDTO> getFieldConfigs(String strTabKey) {
        if (String.isBlank(strTabKey)) return new List<FieldConfigDTO>();

        // FIX: added Object_Name__c to SELECT
        String soql = 'SELECT Tab_Key__c, Field_API_Name__c, Label__c, Display_Order__c, Is_Active__c, ' +
                      'Is_Mandatory__c, Is_Read_Only__c, Field_Type__c, Section_Group__c, Object_Name__c, ' +
                      'Visibility_Condition_Field__c, Visibility_Condition_Value__c, Lock_After_Stage__c ' +
                      'FROM SO_Field_Config__mdt WHERE Is_Active__c = true AND Tab_Key__c = \'' +
                      String.escapeSingleQuotes(strTabKey) + '\' ORDER BY Display_Order__c ASC';

        List<SObject> rows = Database.query(soql);
        List<FieldConfigDTO> dtos = new List<FieldConfigDTO>();
        Map<String, Map<String, Schema.SObjectField>> sObjFieldMaps = new Map<String, Map<String, Schema.SObjectField>>();

        for (SObject row : rows) {
            FieldConfigDTO dto = new FieldConfigDTO();
            dto.tabKey                   = (String)  row.get('Tab_Key__c');
            dto.fieldApiName             = (String)  row.get('Field_API_Name__c');
            dto.label                    = (String)  row.get('Label__c');
            Decimal rawOrd               = (Decimal) row.get('Display_Order__c');
            dto.displayOrder             = rawOrd != null ? rawOrd.intValue() : 0;
            dto.isActive                 = (Boolean) row.get('Is_Active__c');
            dto.isMandatory              = (Boolean) row.get('Is_Mandatory__c');
            dto.isReadOnly               = (Boolean) row.get('Is_Read_Only__c');
            dto.fieldType                = (String)  row.get('Field_Type__c');
            dto.sectionGroup             = (String)  row.get('Section_Group__c');
            dto.objectName               = (String)  row.get('Object_Name__c');
            dto.visibilityConditionField = (String)  row.get('Visibility_Condition_Field__c');
            dto.visibilityConditionValue = (String)  row.get('Visibility_Condition_Value__c');
            dto.lockAfterStage           = (String)  row.get('Lock_After_Stage__c');

            // Populate picklist options (flat list + dependent map when applicable)
            if ('picklist'.equalsIgnoreCase(dto.fieldType) && String.isNotBlank(dto.fieldApiName)) {
                String objName = String.isNotBlank(dto.objectName) ? dto.objectName : 'Order';
                if (!sObjFieldMaps.containsKey(objName)) {
                    try {
                        Schema.SObjectType t = Schema.getGlobalDescribe().get(objName);
                        sObjFieldMaps.put(objName, t != null ? t.getDescribe().fields.getMap() : new Map<String, Schema.SObjectField>());
                    } catch (Exception ex) {
                        sObjFieldMaps.put(objName, new Map<String, Schema.SObjectField>());
                    }
                }
                Map<String, Schema.SObjectField> fm = sObjFieldMaps.get(objName);
                dto.options = picklistValues(fm, dto.fieldApiName);

                // Detect dependent picklist and build controllingValue → validOptions map.
                // For State/Country picklists the real metadata lives on the *Code field
                // (BillingState is a text field with no entries); resolve to that.
                Schema.SObjectField sf = fm.get(dto.fieldApiName.toLowerCase());
                Boolean usingCodeField = false;
                if (sf != null && sf.getDescribe().getPicklistValues().isEmpty()) {
                    Schema.SObjectField codeSf = fm.get(dto.fieldApiName.toLowerCase() + 'code');
                    if (codeSf != null) {
                        sf = codeSf;
                        usingCodeField = true;
                    }
                }
                if (sf != null) {
                    Schema.DescribeFieldResult dfr = sf.getDescribe();
                    if (dfr.isDependentPicklist()) {
                        Schema.SObjectField ctrlField = dfr.getController();
                        if (ctrlField != null) {
                            String ctrlName = ctrlField.getDescribe().getName();
                            // BillingCountryCode → BillingCountry (the label-bearing field on the record)
                            if (usingCodeField && ctrlName.endsWith('Code')) {
                                ctrlName = ctrlName.removeEnd('Code');
                            }
                            dto.controllingFieldApiName = ctrlName;
                            dto.dependentOptionsMap     = buildDependentMap(fm, dfr.getName(), ctrlField, usingCodeField);
                        }
                    }
                }
            }

            dtos.add(dto);
        }
        return dtos;
    }

    private static List<String> picklistValues(Map<String, Schema.SObjectField> fm, String apiName) {
        List<String> opts = new List<String>();
        try {
            if (fm == null || !fm.containsKey(apiName.toLowerCase())) return opts;
            List<Schema.PicklistEntry> entries = fm.get(apiName.toLowerCase()).getDescribe().getPicklistValues();
            if (entries.isEmpty()) {
                // State/Country picklists enabled: BillingCountry is a text field with no entries.
                // Account.BillingCountryCode / BillingStateCode carry proper country/state name labels.
                String codeKey = apiName.toLowerCase() + 'code';
                Map<String, Schema.SObjectField> accFm = Schema.SObjectType.Account.fields.getMap();
                Schema.SObjectField codeSf = accFm.containsKey(codeKey) ? accFm.get(codeKey) : fm.get(codeKey);
                if (codeSf != null) {
                    for (Schema.PicklistEntry e : codeSf.getDescribe().getPicklistValues()) {
                        if (e.isActive()) opts.add(e.getLabel());
                    }
                }
                return opts;
            }
            for (Schema.PicklistEntry e : entries) {
                if (e.isActive()) opts.add(e.getValue());
            }
        } catch (Exception ex) { }
        return opts;
    }

    /**
     * Builds a map of controllingValue → List<validDependentValue>
     * Uses the validFor bitmask encoded in each PicklistEntry.
     * The bitmask is base64-encoded; bit i set means valid when controlling field = index i.
     */
    private static Map<String, List<String>> buildDependentMap(
        Map<String, Schema.SObjectField> fm,
        String dependentApiName,
        Schema.SObjectField ctrlField,
        Boolean useLabels
    ) {
        Map<String, List<String>> result = new Map<String, List<String>>();
        try {
            // Build ordered list of active controlling values (order = bit index).
            // For State/Country (useLabels=true) we key by label since BillingCountry
            // / BillingState on the record hold labels (e.g. "India"), not codes ("IN").
            List<String> ctrlValues = new List<String>();
            for (Schema.PicklistEntry ce : ctrlField.getDescribe().getPicklistValues()) {
                if (ce.isActive()) {
                    String key = useLabels ? ce.getLabel() : ce.getValue();
                    ctrlValues.add(key);
                    result.put(key, new List<String>());
                }
            }

            // Serialize dependent entries so we can access the validFor bitmask string
            Schema.SObjectField depField = fm.get(dependentApiName.toLowerCase());
            if (depField == null) return result;

            List<Schema.PicklistEntry> depEntries = depField.getDescribe().getPicklistValues();
            String jsonEntries = JSON.serialize(depEntries);
            List<Object> rawList = (List<Object>) JSON.deserializeUntyped(jsonEntries);

            for (Object raw : rawList) {
                Map<String, Object> entry  = (Map<String, Object>) raw;
                Boolean             active = (Boolean) entry.get('active');
                if (active == null || !active) continue;

                String depValue = useLabels ? (String) entry.get('label') : (String) entry.get('value');
                String validFor = (String) entry.get('validFor'); // base64 bitmask

                if (String.isBlank(validFor)) {
                    // No restriction — valid for ALL controlling values
                    for (String cv : ctrlValues) result.get(cv).add(depValue);
                    continue;
                }

                // Decode base64 → hex string, then test each bit
                String hexStr = EncodingUtil.convertToHex(EncodingUtil.base64Decode(validFor));
                for (Integer i = 0; i < ctrlValues.size(); i++) {
                    Integer byteIndex = i / 8;
                    Integer bitIndex  = 7 - Math.mod(i, 8);
                    if (byteIndex * 2 + 1 >= hexStr.length()) continue;
                    Integer byteVal = hexCharToInt(hexStr.substring(byteIndex * 2, byteIndex * 2 + 2));
                    if ((byteVal & intPow2(bitIndex)) != 0) {
                        result.get(ctrlValues[i]).add(depValue);
                    }
                }
            }
        } catch (Exception ex) {
            System.debug('buildDependentMap error: ' + ex.getMessage());
        }
        return result;
    }

    private static Integer hexCharToInt(String hex) {
        final String chars = '0123456789abcdef';
        Integer val = 0;
        for (Integer i = 0; i < hex.length(); i++) {
            val = val * 16 + chars.indexOf(hex.substring(i, i + 1).toLowerCase());
        }
        return val;
    }

    private static Integer intPow2(Integer exp) {
        Integer result = 1;
        for (Integer i = 0; i < exp; i++) result *= 2;
        return result;
    }

    // ─── BOM Columns (hardcoded from known OrderItem schema) ────────────────

    public static List<ColumnDTO> getBomFieldSetColumns() {
        // Returns the fixed BOM display columns — no FieldSet dependency
        List<ColumnDTO> cols = new List<ColumnDTO>();
        cols.add(new ColumnDTO('Brand__c',           'Brand'));
        cols.add(new ColumnDTO('Product_Name__c',    'Product Name'));
        cols.add(new ColumnDTO('Product_Model_No__c','Model #'));
        cols.add(new ColumnDTO('Product_Part_No__c', 'Part #'));
        cols.add(new ColumnDTO('Quantity',           'Qty'));
        cols.add(new ColumnDTO('UnitPrice',          'Unit Price'));
        cols.add(new ColumnDTO('Unit_Sales_Price__c','Unit Sales Price'));
        cols.add(new ColumnDTO('Total_Price__c',     'Total Price'));
        cols.add(new ColumnDTO('Principal_Name__c',  'Principal'));
        return cols;
    }

    // ─── FOC Items ───────────────────────────────────────────────────────────
    // FOCs are created on the Quote (Quote__c = quoteId).
    // Sales_Order__c is now a Lookup — updateable. We simply update it in-place.

    public static List<Free_Of_Cost_Supplies__c> getFocItems(Id idOrder) {
        if (idOrder == null) return new List<Free_Of_Cost_Supplies__c>();

        // Get the Quote linked to this Order
        List<Order> orders = [SELECT QuoteId FROM Order WHERE Id = :idOrder LIMIT 1];
        Id quoteId = orders.isEmpty() ? null : orders[0].QuoteId;
        if (quoteId == null) return new List<Free_Of_Cost_Supplies__c>();

        // Return all FOC records on this Quote (Sales_Order__c may or may not be stamped yet)
        return [
            SELECT Id, Name, Brand__c, Description__c, Quantity__c, Value__c,
                   Inkarp_FOC__c, Product_Manager_Approval_Status__c,
                   Sales_Order__c, Quote__c, Product__c, Vendor_Quote_Attached_Status__c,
                   (SELECT ContentDocumentId, ContentDocument.FileType, ContentDocument.Title
                    FROM ContentDocumentLinks)
            FROM Free_Of_Cost_Supplies__c
            WHERE Quote__c = :quoteId
            ORDER BY CreatedDate ASC
        ];
    }

    /**
     * Stamps Sales_Order__c on all FOC records that belong to this Order's Quote
     * but don't yet have the Sales_Order__c set.
     * Idempotent — skips records that are already stamped with this Order.
     *
     * @return number of records updated (0 = already stamped or nothing to stamp)
     */
    public static Integer stampFocSalesOrder(Id idOrder) {
        if (idOrder == null) return 0;

        List<Order> orders = [SELECT QuoteId FROM Order WHERE Id = :idOrder LIMIT 1];
        if (orders.isEmpty() || orders[0].QuoteId == null) return 0;
        Id quoteId = orders[0].QuoteId;

        // Only update records that are not yet stamped with this Order
        List<Free_Of_Cost_Supplies__c> toUpdate = [
            SELECT Id FROM Free_Of_Cost_Supplies__c
            WHERE Quote__c = :quoteId
            AND Sales_Order__c = null
        ];
        if (toUpdate.isEmpty()) return 0;

        for (Free_Of_Cost_Supplies__c foc : toUpdate) {
            foc.Sales_Order__c = idOrder;
        }

        update toUpdate;
        update new Order(Id = idOrder, FreeOfCostSupplyIncluded__c = 'Yes');
        return toUpdate.size();
    }

    // ─── Order Header (dynamic SOQL — safe for partial field deployment) ─────

    public static List<Order> getSalesOrder(Id idOrder) {
        if (idOrder == null) return new List<Order>();

        // Account.Name fetched via relationship for read-only display in Setup tab
        String base = 'Id, OrderNumber, Status, EffectiveDate, PoNumber, PoDate, AccountId, Account.Name, ' +
                      'Account.BillingStreet, Account.BillingCity, Account.BillingState, ' +
                      'Account.BillingPostalCode, Account.BillingCountry, ' +
                      'Account.ShippingStreet, Account.ShippingCity, Account.ShippingState, ' +
                      'Account.ShippingPostalCode, Account.ShippingCountry, ' +
                      'Account.Billing_GST__c, Account.Shipping_GST__c, Account.Account_Type__c, ' +
                      'QuoteId, Quote.Name, Quote.ContactId, OriginalOrderId, ' +
                      'BillToContactId, BillToContact.Name, BillToContact.Email, BillToContact.Phone, BillToContact.Department, ' +
                      'ShipToContactId, ShipToContact.Name, ShipToContact.Email, ShipToContact.Phone, ShipToContact.Department, ' +
                      'Quote.IQ_OQ__c, Quote.PQ__c, Quote.Cost_of_IQ_OQ__c, ' +
                      'Quote.Additional_Warranty_Terms_Value__c, Quote.AMC__c, ' +
                      'Quote.Enter_ValuePQ__c, Quote.Enter_ValueIQOQ__c, Quote.Enter_ValueAMC__c, ' +
                      'Quote.Transportation_Charges_Value__c, ' +
                      'Quote.Additional_Warranty_Terms__c, Quote.Transportation_Charges__c, ' +
                      'Quote.Additional_AMC_After_Warranty_Period__c, ' +
                      'Quote.Po_Number__c, Quote.PO_Date__c, ' +
                      'Quote.Quotation_Type__c, Quote.CurrencyIsoCode, ' +
                      'Quote.OwnerId, Quote.OpportunityId, ' +
                      'Quote.Payment_Terms__c, ' +
                      'ContractId, Description, TotalAmount, ' +
                      'CurrencyIsoCode, ' +
                      'BillingStreet, BillingCity, BillingState, BillingPostalCode, BillingCountry, ' +
                      'ShippingStreet, ShippingCity, ShippingState, ShippingPostalCode, ShippingCountry';

        List<String> custom = new List<String>{
            // Setup tab — order reference
            'Quote_Reference__c','PO_Reference__c','PO_Date__c','TotalPrice__c',
            'Bill_to_GST__c','Ship_to_GST__c','Other_Payment_Terms__c',
            // Setup tab — order details
            'PO_Terms__c','Type_of_Order__c',
            // Order Information additional fields
            'Checklist_Reference__c','Order_To__c',
            'Sales_Customer_Service_Personnel_Incharg__c','Branch__c','Region__c',
            // Setup tab — port & shipment
            'Port_of_Destination__c','Mode_of_Shipment__c','Insurance__c',
            // Setup tab — commercial add-ons (corrected API names)
            'Additional_Warranty__c','Additional_Warranty_Duration__c','Warranty_Cost__c',
            'AMC_offered_to_the_customer__c','AMC_Duration__c','AMC_Cost__c',
            'PBG__c','Value_of_PBG__c','Period_of_PBG__c','Cost_of_PBG__c',
            'Installation_costs__c','Clearance_Charges__c','Customs_Duty_Charges__c','Overall_Expenses__c',
            'Transporation_Charges__c',
            // Margin Calculation fields (Admin-only FLS)
            'Gross_Profit__c','Net_Profit__c','Net_Profit_Pct__c',
            // EMD details — visible when Account.Account_Type__c = Government
            'EMD_Submitted__c','Value_of_EMD__c','EMD_Collection_target_date__c',
            'DD_No__c','Date_of_DD__c',
            // Freight Forwarder fields — visible when PO_Terms__c = FOB
            'Freight_Forwarder_Name__c','Freight_Forwarder_Address__c',
            'Freight_Forwarder_Contact_Name__c','Freight_Forwarder_Contact_Email_ID__c',
            'Freight_Forwarder_Contact_Number__c',
            // Setup tab — exchange rate
            'Setup_Frozen__c','Exchange_Rate__c',
            // Setup tab — compliance
            'EPCG_Licence__c','End_User_Certificate__c','Expected_Delivery_Date__c',
            'List_of_Shipping_Documents__c','Special_Request__c',
            // Setup tab — payment terms + CAD banking
            'Payment_Terms__c','CADTerms__c',
            'Bank_Name__c','IFSC_Code__c','Branch_Name__c','SWIFT_CODE__c',
            'Account_Holder_Name__c','BankAddress__c','Email_ID__c',
            // Setup tab — financial summary
            'SubTotal__c','Discount__c','Total_GST__c','GrandTotal__c',
            // BOM tab
            'BOM_Confirmed__c','FreeOfCostSupplyIncluded__c',
            // Commission tab
            'Commission_Payable__c','Commission_Approved__c',
            'Account_Number__c','Account_Number_Masked__c','IFSC_Masked__c',
            'Commission_Amount__c','PAN_Number__c','Commission_Type__c',
            // Profitability tab
            'Margin_Pct__c','Margin_Approved__c',
            'Total_Cost__c','Cost_Of_IQ_OQ__c','Is_IQ_OQ_in_our_scope__c',
            'Cost_Of_PQ__c','Is_PQ_in_scope__c',
            'Payment_Status_SO__c','BG_Required__c',
            'Amount_Received__c','Payment_Received_Date__c','Payment_Followup_Date__c',
            'Pending_Payment_Amount__c','Pending_Payment_Pct__c',
            'Collection_Target_Date__c','BG_Value__c','BG_Collection_target_date__c','BG_submitted__c',
            'End_User_Name__c','End_User_Contact_Number__c','End_User_Email__c',
            'End_User_Department__c','End_User_Detail_Approval_Status__c',
            'Status__c',
            'Contact_person_Name__c','Contact_person_Email__c',
            'Contact_person_Contact__c','Contact_person_Department__c',
            'Contact_person_Designation__c','Doc_Pay_POC_Contact__c',
            'Total_Pending_Qty__c','Multi_Brand_SO__c','Master_SO__c',
            // Quote-sourced picklist fields — pre-populated from Quote, locked for non-admins
            'Additional_Warranty_Terms__c','Transportation_Charges__c',
            'PQ__c','IQ_OQ__c','Additional_AMC_After_Warranty_Period__c'
        };

        Map<String, Schema.SObjectField> fm = Schema.SObjectType.Order.fields.getMap();
        List<String> valid = new List<String>();
        for (String f : custom) { if (fm.containsKey(f.toLowerCase())) valid.add(f); }

        String soql = 'SELECT ' + base + (!valid.isEmpty() ? ', ' + String.join(valid, ', ') : '') +
                      ' FROM Order WHERE Id = \'' + String.valueOf(idOrder) + '\' LIMIT 1';
        return Database.query(soql);
    }

    // ─── Opportunity Primary Contact Role ────────────────────────────────────
    // Quote.Owner is polymorphic so we can't traverse OpportunityContactRoles
    // inline. Query separately by OpportunityId.

    public static Map<String, String> getPrimaryContact(Id opportunityId) {
        Map<String, String> result = new Map<String, String>();
        if (opportunityId == null) return result;
        try {
            List<OpportunityContactRole> roles = [
                SELECT Contact.Id, Contact.Name, Contact.FirstName, Contact.LastName,
                       Contact.Department, Contact.Email, Contact.Phone, Contact.Designation__c
                FROM OpportunityContactRole
                WHERE OpportunityId = :opportunityId AND IsPrimary = true
                LIMIT 1
            ];
            if (!roles.isEmpty()) {
                result.put('Id',          roles[0].Contact.Id);
                result.put('Name',        roles[0].Contact.Name);
                result.put('FirstName',   roles[0].Contact.FirstName);
                result.put('LastName',    roles[0].Contact.LastName);
                result.put('Department',  roles[0].Contact.Department);
                result.put('Email',       roles[0].Contact.Email);
                result.put('Phone',       roles[0].Contact.Phone);
                result.put('Designation__c', roles[0].Contact.Designation__c);
            }
        } catch (Exception e) {
            System.debug('getPrimaryContact error: ' + e.getMessage());
        }
        return result;
    }

    // ─── Save POC Contact Fields ─────────────────────────────────────────────

    public static Contact savePOCContactFields(Id contactId, String fieldMapJson) {
        if (contactId == null || String.isBlank(fieldMapJson)) return null;
        Map<String, Object> mapFields = (Map<String, Object>) JSON.deserializeUntyped(fieldMapJson);
        Map<String, Schema.SObjectField> fm = Schema.SObjectType.Contact.fields.getMap();
        Contact c = new Contact(Id = contactId);

        for (String k : mapFields.keySet()) {
            String kLower = k.toLowerCase();
            if (!fm.containsKey(kLower)) continue;
            Object rawVal = mapFields.get(k);
            Schema.DisplayType dt = fm.get(kLower).getDescribe().getType();
            try {
                if (dt == Schema.DisplayType.PICKLIST || dt == Schema.DisplayType.MULTIPICKLIST) {
                    c.put(k, rawVal == null ? null : String.valueOf(rawVal).trim());
                } else if (dt == Schema.DisplayType.BOOLEAN) {
                    c.put(k, rawVal == null ? false : Boolean.valueOf(String.valueOf(rawVal)));
                } else {
                    c.put(k, rawVal == null ? null : String.valueOf(rawVal));
                }
            } catch (Exception e) {
                System.debug('savePOCContactFields: could not set ' + k + ' | ' + e.getMessage());
            }
        }

        update c;
        return c;
    }

    // ─── Quote Owner Fields ──────────────────────────────────────────────────
    // Quote.Owner is a polymorphic field (User or Queue) — traversing it in the
    // main Order SOQL causes "No such column on entity Name". Query the User directly.

    public static Map<String, String> getOwnerFields(Id ownerId) {
        Map<String, String> result = new Map<String, String>();
        if (ownerId == null) return result;
        try {
            List<User> users = [SELECT Branch__c, Region__c FROM User WHERE Id = :ownerId LIMIT 1];
            if (!users.isEmpty()) {
                result.put('Branch__c', users[0].Branch__c);
                result.put('Region__c', users[0].Region__c);
            }
        } catch (Exception e) {
            System.debug('getOwnerFields error: ' + e.getMessage());
        }
        return result;
    }

    // ─── Order Items (dynamic SOQL) ──────────────────────────────────────────

    public static List<OrderItem> getOrderItems(Id idOrder) {
        if (idOrder == null) return new List<OrderItem>();

        // Exact fields from OrderItem schema — no FieldSet, no dynamic guessing
        String soql = 'SELECT ' +
            'Id, OrderId, PricebookEntryId, Quantity, CurrencyIsoCode, ' +
            'UnitPrice, ListPrice, TotalPrice, Description, OrderItemNumber, ' +
            // BOM display fields
            'Brand__c, Product_Name__c, Product_Model_No__c, Product_Part_No__c, ' +
            'Unit_Sales_Price__c, Total_Price__c, SubTotal__c, Grand_Total__c, ' +
            'Discount__c, GST__c, GST_Amount__c, Product_Code__c, Principal_Name__c, ' +
            // Procurement & logistics
            'Inventory_Status__c, Material_Status__c, Order_OC_Number__c, ' +
            'Tentative_Shipment_Date__c, Vendor__c, Shipment_Tracking_URL__c, ' +
            // Dispatch & billing
            'Dispatch_Status__c, Plan_for_Billing__c, Planned_Billed_Quantity__c, ' +
            'Pending_Quantity__c, Pending_Reason__c, Invoice_Number__c, Invoice_Dates__c, ' +
            'Billing_Status__c, Pending_Amount__c, ' +
            // Installation
            'Installation_Status__c, ' +
            // Margin Calculation
            'Net_Price__c, ' +
            // Other
            'Payment_Status__c, SO_Number__c, Ex_Rate__c, INR_Value__c ' +
            'FROM OrderItem WHERE OrderId = \'' + String.valueOf(idOrder) + '\'';
        return Database.query(soql);
    }

    // ─── Save Order ──────────────────────────────────────────────────────────

    // Aliases for Order field API names that may differ from CMT configuration.
    // Keys are lowercase incoming names; values are the canonical Order field API names.
    private static final Map<String, String> ORDER_FIELD_ALIASES = new Map<String, String>{
        'billing_gst__c'  => 'Bill_to_GST__c',
        'shipping_gst__c' => 'Ship_to_GST__c'
    };

    public static List<Order> saveOrderFields(Id idOrder, String fieldMapJson) {
        if (idOrder == null || String.isBlank(fieldMapJson)) return new List<Order>();
        Map<String, Object> mapFields      = (Map<String, Object>) JSON.deserializeUntyped(fieldMapJson);
        Map<String, Schema.SObjectField>  mapOrderFields = Schema.SObjectType.Order.fields.getMap();
        Order soToUpdate = new Order(Id = idOrder);

        for (String k : mapFields.keySet()) {
            String originalKey = k; // retain original key so we can fetch the value after aliasing
            String kLower = k.toLowerCase();
            // Resolve alias (e.g. Shipping_GST__c → Ship_to_GST__c) if needed
            if (ORDER_FIELD_ALIASES.containsKey(kLower)) {
                k      = ORDER_FIELD_ALIASES.get(kLower);
                kLower = k.toLowerCase();
            }
            if (!mapOrderFields.containsKey(kLower)) continue;

            Object rawVal = mapFields.get(originalKey); // fetch value using original key, not the aliased one
            Schema.SObjectField sField        = mapOrderFields.get(kLower);
            Schema.DescribeFieldResult dfr    = sField.getDescribe();
            Schema.DisplayType displayType    = dfr.getType();

            try {
                // Restricted picklist fields require an explicit String cast.
                // JSON.deserializeUntyped returns Object — putting a bare Object
                // into a restricted picklist triggers INVALID_OR_NULL_FOR_RESTRICTED_PICKLIST
                // at DML time even when the value is valid. Casting to String fixes it.
                if (displayType == Schema.DisplayType.PICKLIST
                    || displayType == Schema.DisplayType.MULTIPICKLIST) {
                    String pickVal = rawVal == null ? null : String.valueOf(rawVal).trim();
                    if (pickVal != null) {
                        Set<String> validVals = new Set<String>();
                        for (Schema.PicklistEntry pe : dfr.getPicklistValues()) {
                            if (pe.isActive()) validVals.add(pe.getValue());
                        }
                        if (!validVals.isEmpty() && !validVals.contains(pickVal)) continue; // skip invalid
                    }
                    soToUpdate.put(k, pickVal);
                } else if (displayType == Schema.DisplayType.BOOLEAN) {
                    soToUpdate.put(k, rawVal == null ? false : Boolean.valueOf(String.valueOf(rawVal)));
                } else if (displayType == Schema.DisplayType.INTEGER) {
                    soToUpdate.put(k, rawVal == null ? null : Integer.valueOf(String.valueOf(rawVal)));
                } else if (displayType == Schema.DisplayType.DOUBLE
                           || displayType == Schema.DisplayType.CURRENCY
                           || displayType == Schema.DisplayType.PERCENT) {
                    soToUpdate.put(k, rawVal == null ? null : Decimal.valueOf(String.valueOf(rawVal)));
                } else if (displayType == Schema.DisplayType.DATE) {
                    soToUpdate.put(k, rawVal == null ? null : Date.valueOf(String.valueOf(rawVal)));
                } else if (displayType == Schema.DisplayType.DATETIME) {
                    soToUpdate.put(k, rawVal == null ? null : Datetime.valueOfGmt(String.valueOf(rawVal)));
                } else {
                    // Text, textarea, email, phone, url, reference, etc.
                    soToUpdate.put(k, rawVal == null ? null : String.valueOf(rawVal));
                }
            } catch (Exception e) {
                // Log and skip — never let one bad field kill the whole save
                System.debug('saveOrderFields: could not set ' + k + ' = ' + rawVal + ' | ' + e.getMessage());
            }
        }

        List<Order> lst = new List<Order>{ soToUpdate };
        update lst;
        return lst;
    }

    // ─── Save Order Items ────────────────────────────────────────────────────

    public static List<OrderItem> saveOrderItems(String itemListJson) {
        if (String.isBlank(itemListJson)) return new List<OrderItem>();
        List<Object> raw = (List<Object>) JSON.deserializeUntyped(itemListJson);
        if (raw == null || raw.isEmpty()) return new List<OrderItem>();
        Map<String, Schema.SObjectField> oiFields = Schema.SObjectType.OrderItem.fields.getMap();
        List<OrderItem> upserts = new List<OrderItem>();
        for (Object o : raw) {
            Map<String, Object> row = (Map<String, Object>) o;
            OrderItem oi = new OrderItem();
            for (String k : row.keySet()) {
                String kLower = k.toLowerCase();
                if (!oiFields.containsKey(kLower)) continue;
                Object rawVal = row.get(k);
                Schema.DisplayType dt = oiFields.get(kLower).getDescribe().getType();
                try {
                    if (dt == Schema.DisplayType.PICKLIST || dt == Schema.DisplayType.MULTIPICKLIST) {
                        oi.put(k, rawVal == null ? null : String.valueOf(rawVal).trim());
                    } else if (dt == Schema.DisplayType.BOOLEAN) {
                        oi.put(k, rawVal == null ? false : Boolean.valueOf(String.valueOf(rawVal)));
                    } else if (dt == Schema.DisplayType.INTEGER) {
                        oi.put(k, rawVal == null ? null : Integer.valueOf(String.valueOf(rawVal)));
                    } else if (dt == Schema.DisplayType.DOUBLE || dt == Schema.DisplayType.CURRENCY || dt == Schema.DisplayType.PERCENT) {
                        oi.put(k, rawVal == null ? null : Decimal.valueOf(String.valueOf(rawVal)));
                    } else if (dt == Schema.DisplayType.DATE) {
                        oi.put(k, rawVal == null ? null : Date.valueOf(String.valueOf(rawVal)));
                    } else if (dt == Schema.DisplayType.DATETIME) {
                        oi.put(k, rawVal == null ? null : Datetime.valueOfGmt(String.valueOf(rawVal)));
                    } else {
                        oi.put(k, rawVal == null ? null : String.valueOf(rawVal));
                    }
                } catch (Exception e) {
                    System.debug('saveOrderItems: could not set ' + k + ' = ' + rawVal + ' | ' + e.getMessage());
                }
            }
            upserts.add(oi);
        }
        if (!upserts.isEmpty()) upsert upserts;
        return upserts;
    }

    // ─── Approval State ──────────────────────────────────────────────────────

    public static ApprovalStateDTO getApprovalState(Id idOrder) {
        String commission = 'Not Required';
        String margin     = 'Not Required';
        List<String> foc  = new List<String>();
        String profile    = getCurrentUserProfileName();

        if (idOrder == null) return new ApprovalStateDTO(commission, margin, foc, profile);

        try {
            List<ProcessInstance> pis = [
                SELECT Id, Status, ProcessDefinition.Name FROM ProcessInstance
                WHERE TargetObjectId = :idOrder ORDER BY CreatedDate DESC LIMIT 50
            ];
            if (pis.isEmpty()) return new ApprovalStateDTO(commission, margin, foc, profile);

            List<String> cList = new List<String>(), mList = new List<String>(), fList = new List<String>();
            for (ProcessInstance pi : pis) {
                if (pi.ProcessDefinition == null || String.isBlank(pi.ProcessDefinition.Name)) continue;
                String u = pi.ProcessDefinition.Name.toUpperCase();
                if      (u.contains('COMMISSION')) cList.add(pi.Status);
                else if (u.contains('MARGIN'))     mList.add(pi.Status);
                else if (u.contains('FOC'))        fList.add(pi.Status);
            }
            commission = reduceStatuses(cList, commission);
            margin     = reduceStatuses(mList, margin);
            if (!fList.isEmpty()) foc.add(reduceStatuses(fList, 'Not Required'));
        } catch (Exception e) { }

        return new ApprovalStateDTO(commission, margin, foc, profile);
    }

    private static String getCurrentUserProfileName() {
        try {
            return [SELECT Profile.Name FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1].Profile.Name;
        } catch (Exception e) { return ''; }
    }

    private static String reduceStatuses(List<String> statuses, String def) {
        if (statuses.isEmpty()) return def;
        Boolean rej = false, pend = false, appr = false;
        for (String s : statuses) {
            if (String.isBlank(s)) continue;
            String u = s.toUpperCase();
            if      (u.contains('REJECT'))               rej  = true;
            else if (u.contains('PEND') || u.contains('SUBMIT')) pend = true;
            else if (u.contains('APPROV'))               appr = true;
        }
        if (rej)  return 'Rejected';
        if (pend) return 'Pending';
        if (appr) return 'Approved';
        return def;
    }
}