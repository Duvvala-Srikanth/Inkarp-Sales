public with sharing class SalesOrderManagerCtrl {

    @AuraEnabled(cacheable=true)
    public static List<SalesOrderManagerService.TabConfigDTO> getTabConfigs() {
        return SalesOrderManagerService.getTabConfigs();
    }

    @AuraEnabled // NOT cacheable — CMT changes must reflect immediately
    public static List<SalesOrderManagerService.FieldConfigDTO> getFieldConfigs(String tabKey) {
        return SalesOrderManagerService.getFieldConfigs(tabKey);
    }

    @AuraEnabled
    public static List<Order> getSalesOrder(Id orderId) {
        return SalesOrderManagerService.getSalesOrder(orderId);
    }

    @AuraEnabled(cacheable=true)
    public static Map<String, String> getPrimaryContact(Id opportunityId) {
        try {
            return SalesOrderManagerService.getPrimaryContact(opportunityId);
        } catch (Exception e) {
            AuraHandledException auraEx = new AuraHandledException(e.getMessage());
            auraEx.setMessage(e.getMessage());
            throw auraEx;
        }
    }

    @AuraEnabled(cacheable=true)
    public static Map<String, String> getOwnerFields(Id ownerId) {
        return SalesOrderManagerService.getOwnerFields(ownerId);
    }

    @AuraEnabled
    public static List<OrderItem> getOrderItems(Id orderId) {
        return SalesOrderManagerService.getOrderItems(orderId);
    }

    @AuraEnabled
    public static List<Order> saveOrderFields(Id orderId, String fieldMapJson) {
        try {
            return SalesOrderManagerService.saveOrderFields(orderId, fieldMapJson);
        } catch (Exception e) {
            AuraHandledException auraEx = new AuraHandledException(e.getMessage());
            auraEx.setMessage(e.getMessage());
            throw auraEx;
        }
    }

    @AuraEnabled
    public static List<OrderItem> saveOrderItems(String itemListJson) {
        try {
            return SalesOrderManagerService.saveOrderItems(itemListJson);
        } catch (Exception e) {
            AuraHandledException auraEx = new AuraHandledException(e.getMessage());
            auraEx.setMessage(e.getMessage());
            throw auraEx;
        }
    }

    @AuraEnabled
    public static SalesOrderManagerService.ApprovalStateDTO getApprovalState(Id orderId) {
        try {
            return SalesOrderManagerService.getApprovalState(orderId);
        } catch (Exception e) {
            AuraHandledException auraEx = new AuraHandledException(e.getMessage());
            auraEx.setMessage(e.getMessage());
            throw auraEx;
        }
    }

    @AuraEnabled(cacheable=true)
    public static List<SalesOrderManagerService.ColumnDTO> getBomFieldSetColumns() {
        return SalesOrderManagerService.getBomFieldSetColumns();
    }

    @AuraEnabled
    public static Contact savePOCContactFields(Id contactId, String fieldMapJson) {
        try {
            return SalesOrderManagerService.savePOCContactFields(contactId, fieldMapJson);
        } catch (Exception e) {
            AuraHandledException auraEx = new AuraHandledException(e.getMessage());
            auraEx.setMessage(e.getMessage());
            throw auraEx;
        }
    }

    @AuraEnabled
    public static List<Free_Of_Cost_Supplies__c> getFocItems(Id orderId) {
        return SalesOrderManagerService.getFocItems(orderId);
    }

    @AuraEnabled
    public static Integer stampFocSalesOrder(Id orderId) {
        try {
            return SalesOrderManagerService.stampFocSalesOrder(orderId);
        } catch (Exception e) {
            AuraHandledException auraEx = new AuraHandledException(e.getMessage());
            auraEx.setMessage(e.getMessage());
            throw auraEx;
        }
    }

    @AuraEnabled
    public static List<Map<String, String>> getInstallationFiles(List<Id> orderItemIds) {
        try {
            List<ContentDocumentLink> links = [
                SELECT ContentDocumentId, ContentDocument.Title, ContentDocument.FileExtension, LinkedEntityId
                FROM ContentDocumentLink
                WHERE LinkedEntityId IN :orderItemIds
                ORDER BY ContentDocument.CreatedDate DESC
            ];
            List<Map<String, String>> result = new List<Map<String, String>>();
            for (ContentDocumentLink link : links) {
                result.add(new Map<String, String>{
                    'id'     => link.ContentDocumentId,
                    'title'  => link.ContentDocument.Title,
                    'ext'    => link.ContentDocument.FileExtension,
                    'itemId' => link.LinkedEntityId
                });
            }
            return result;
        } catch (Exception e) {
            AuraHandledException auraEx = new AuraHandledException(e.getMessage());
            auraEx.setMessage(e.getMessage());
            throw auraEx;
        }
    }
}