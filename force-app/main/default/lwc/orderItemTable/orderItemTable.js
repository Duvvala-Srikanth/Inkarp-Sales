import { LightningElement, api, wire, track } from 'lwc';
import getOrderItems from '@salesforce/apex/OrderItemController.getOrderItems';
import getPicklistValues from '@salesforce/apex/OrderItemController.getPicklistValues';
import updateStatuses from '@salesforce/apex/OrderItemController.updateStatuses';
import checkEditAccess from '@salesforce/apex/OrderItemController.checkEditAccess';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

export default class OrderItemTable extends LightningElement {
    @api recordId;
    @track orderItems = [];
    @track originalOrderItems = [];
    @track error;
    @track isEditable = false;

    @track inventoryStatusOptions = [];
    @track paymentStatusOptions = [];
    @track materialStatusOptions = [];
    @track dispatchStatusOptions = [];
    @track installationStatusOptions = [];
    @track planBillingOptions = [];
    @track pendingReasonOptions = [];

    connectedCallback() {
        checkEditAccess().then(result => {
            this.isEditable = result;
        }).catch(error => {
            this.error = error?.body?.message || error.message;
        });
    }

    @wire(getOrderItems, { orderId: '$recordId' })
    wiredItems({ error, data }) {
        if (data) {
            this.orderItems = data.map(item => this.prepareItem(item));
            this.originalOrderItems = JSON.parse(JSON.stringify(this.orderItems));
        } else if (error) {
            this.error = error?.body?.message || error.message;
        }
    }

    @wire(getPicklistValues)
    wiredPicklists({ error, data }) {
        if (data) {
            this.inventoryStatusOptions = data.Inventory_Status__c?.map(val => ({ label: val, value: val })) || [];
            this.paymentStatusOptions = data.Payment_Status__c?.map(val => ({ label: val, value: val })) || [];
            this.materialStatusOptions = data.Material_Status__c?.map(val => ({ label: val, value: val })) || [];
            this.dispatchStatusOptions = data.Dispatch_Status__c?.map(val => ({ label: val, value: val })) || [];
            this.installationStatusOptions = data.Installation_Status__c?.map(val => ({ label: val, value: val })) || [];
            this.planBillingOptions = data.Plan_for_Billing__c?.map(val => ({ label: val, value: val })) || [];
            this.pendingReasonOptions = data.Pending_Reason__c?.map(val => ({ label: val, value: val })) || [];
        } else if (error) {
            this.error = error?.body?.message || error.message;
        }
    }

    prepareItem(item) {
        item = { ...item };
        item.Payment_Status__c = item.Payment_Status__c || 'Pending';
        const isNonStock = item.Inventory_Status__c === 'Non-Stock';
        const showDispatchInstall = item.Inventory_Status__c === 'Stock' || 
            (isNonStock && item.Material_Status__c === 'Received in Stock');
        
        const showMaterialStatus = isNonStock;
        const showVendorField = showDispatchInstall && 
            (item.Dispatch_Status__c === 'Fully Dispatched' || item.Dispatch_Status__c === 'Partially Dispatched');

        const showInvoiceFields = (showDispatchInstall && item.Dispatch_Status__c === 'Fully Dispatched') ||
                                   (showDispatchInstall && item.Dispatch_Status__c === 'Partially Dispatched');

        const showOrderOC = item.Material_Status__c === 'Order Placed to Principal' || item.Material_Status__c === 'Received in Stock';

        const invoiceArray = item.invoiceInputs || (item.Invoice_Number__c ? item.Invoice_Number__c.split(',') : ['']);

        const vendorArray = item.vendorInputs || (item.Vendor__c ? item.Vendor__c.split(',') : ['']);

        const invoiceDateArray = item.invoiceDateInputs || (item.Invoice_Dates__c ? item.Invoice_Dates__c.split(',') : ['']);

        const cloned = {
            ...item,
            invoiceInputs: invoiceArray,
            invoiceDateInputs: invoiceDateArray,
            showOrderOC,
            showInvoiceFields,
            showDispatchInstall,
            showMaterialStatus,
            showVendorField,
            vendorInputs: vendorArray
        };

        if (showDispatchInstall) {
            cloned.Dispatch_Status__c = cloned.Dispatch_Status__c || 'Pending';
            cloned.Installation_Status__c = cloned.Installation_Status__c || 'Pending';
        }

        cloned.PlanBillingEditable = cloned.Quantity > 1;
        if (cloned.Quantity === 1 || cloned.Plan_for_Billing__c === 'Full') {
            cloned.Plan_for_Billing__c = 'Full';
            cloned.Planned_Billed_Quantity__c = cloned.Quantity;
            cloned.PlannedBilledQtyReadonly = true;
        } else {
            cloned.PlannedBilledQtyReadonly = false;
        }

        cloned.Pending_Quantity__c = (cloned.Quantity || 0) - (cloned.Planned_Billed_Quantity__c || 0);
        cloned.showPendingReason = cloned.Pending_Quantity__c > 0;

        return cloned;
    }

    handleChange(event) {
        const field = event.target.name;
        const id = event.target.dataset.id;
        const value = event.detail?.value || event.target.value;

        this.orderItems = this.orderItems.map(item => {
            if (item.Id === id) {
                const updatedItem = { ...item };

                if (field === 'payment') updatedItem.Payment_Status__c = value;
                if (field === 'inventory') {
                    updatedItem.Inventory_Status__c = value;
                    if (value !== 'Non-Stock') updatedItem.Material_Status__c = null;
                }
                if (field === 'material') updatedItem.Material_Status__c = value;
                if (field === 'dispatch') updatedItem.Dispatch_Status__c = value;
                if (field === 'installation') updatedItem.Installation_Status__c = value;
                if (field === 'soNumber') updatedItem.SO_Number__c = value;
                if (field === 'invoiceDate') updatedItem.Invoice_Dates__c = value;
                if (field === 'orderOCNumber') updatedItem.Order_OC_Number__c = value;
                if (field === 'planBilling') updatedItem.Plan_for_Billing__c = value;
                if (field === 'pendingReason') updatedItem.Pending_Reason__c = value;
                if (field === 'vendor') updatedItem.Vendor__c = value;
                if (field === 'plannedBilledQty') {
                    updatedItem.Planned_Billed_Quantity__c = value;
                    updatedItem.Pending_Quantity__c = (updatedItem.Quantity || 0) - (value || 0);
                }

                this.saveSingleItem(this.prepareItem(updatedItem));
                return this.prepareItem(updatedItem);
            }
            return item;
        });
    }

    handleInvoiceChange(event) {
        const rowId = event.target.dataset.rowid;
        const inputIndex = event.target.dataset.index;
        const value = event.target.value;

        this.orderItems = this.orderItems.map(item => {
            if (item.Id === rowId) {
                const updatedInputs = [...item.invoiceInputs];
                updatedInputs[inputIndex] = value;
                return { ...item, invoiceInputs: updatedInputs };
            }
            return item;
        });
    }

    addInvoiceField(event) {
        const rowId = event.target.dataset.rowid;

        this.orderItems = this.orderItems.map(item => {
            if (item.Id === rowId) {
                return { ...item, invoiceInputs: [...item.invoiceInputs, ''] };
            }
            return item;
        });
    }

    
    handleSave() {
        const validItems = this.orderItems.map(item => {
            const cleanedItem = { ...item };

            cleanedItem.Invoice_Number__c = item.invoiceInputs?.filter(Boolean).join(',') || null;
            cleanedItem.Invoice_Dates__c = item.invoiceDateInputs?.filter(Boolean).join(',') || null;
            cleanedItem.Vendor__c = item.vendorInputs?.filter(Boolean).join(',') || null;
            cleanedItem.Pending_Reason__c = item.Pending_Reason__c;
            cleanedItem.Pending_Quantity__c = (item.Quantity || 0) - (item.Planned_Billed_Quantity__c || 0);

            if (!item.showDispatchInstall) {
                cleanedItem.Dispatch_Status__c = null;
                cleanedItem.Installation_Status__c = null;
            }
            if (!item.showInvoiceFields) {
                cleanedItem.Invoice_Number__c = null;
                cleanedItem.Invoice_Dates__c = null;
            }
            if (!item.showMaterialStatus) {
                cleanedItem.Material_Status__c = null;
            }
            if (!item.showOrderOC) {
                cleanedItem.Order_OC_Number__c = null;
            }
            if (!item.showVendorField){
                cleanedItem.Vendor__c = null;
            }

            return cleanedItem;
        });

        updateStatuses({ itemsToUpdate: validItems })
            .then(() => {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Success',
                    message: 'Statuses updated successfully',
                    variant: 'success'
                }));
            })
            .catch(error => {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Error',
                    message: error?.body?.message || error.message,
                    variant: 'error'
                }));
            });
    }



    handleInvoiceDateChange(event) {
        const rowId = event.target.dataset.rowid;
        const inputIndex = event.target.dataset.index;
        const value = event.target.value;

        this.orderItems = this.orderItems.map(item => {
            if (item.Id === rowId) {
                const updatedInputs = [...item.invoiceDateInputs];
                updatedInputs[inputIndex] = value;
                const updatedItem = { ...item, invoiceDateInputs: updatedInputs };
                this.saveSingleItem(updatedItem);
                return updatedItem;
            }
            return item;
        });
    }

    addInvoiceDateField(event) {
        const rowId = event.target.dataset.rowid;

        this.orderItems = this.orderItems.map(item => {
            if (item.Id === rowId) {
                return { ...item, invoiceDateInputs: [...item.invoiceDateInputs, ''] };
            }
            return item;
        });
    }


    saveSingleItem(updatedItem) {
        const cleanedItem = { ...updatedItem };
        cleanedItem.Invoice_Number__c = updatedItem.invoiceInputs?.filter(Boolean).join(',');
        cleanedItem.Invoice_Dates__c = updatedItem.invoiceDateInputs?.filter(Boolean).join(',');
        cleanedItem.Vendor__c = updatedItem.vendorInputs?.filter(Boolean).join(',');
        cleanedItem.Pending_Quantity__c = (updatedItem.Quantity || 0) - (updatedItem.Planned_Billed_Quantity__c || 0);
        

        if (!updatedItem.showDispatchInstall) {
            cleanedItem.Dispatch_Status__c = null;
            cleanedItem.Installation_Status__c = null;
        }
        if (!updatedItem.showInvoiceFields) {
            cleanedItem.Invoice_Number__c = null;
            cleanedItem.Invoice_Dates__c = null;
            
        }
        if (!updatedItem.showMaterialStatus) {
            cleanedItem.Material_Status__c = null;
        }
        
        if (!updatedItem.showOrderOC) {
            cleanedItem.Order_OC_Number__c = null;
        }
        if(!updatedItem.showVendorField){
            cleanedItem.Vendor__c = null;
        }

        updateStatuses({ itemsToUpdate: [cleanedItem] })
            .then(() => {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Saved',
                    message: 'Changes saved',
                    variant: 'success'
                }));
            })
            .catch(error => {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Error',
                    message: error?.body?.message || error.message,
                    variant: 'error'
                }));
            });
    }


    
    handleVendorChange(event) {
        const rowId = event.target.dataset.rowid; // changed from dataset.id to dataset.rowid
        const inputIndex = parseInt(event.target.dataset.index, 10);
        const value = event.target.value;
    
        this.orderItems = this.orderItems.map(item => {
            if (item.Id === rowId) {
                const updatedVendorInputs = [...item.vendorInputs];
                updatedVendorInputs[inputIndex] = value;
                const updatedItem = { ...item, vendorInputs: updatedVendorInputs };
                this.saveSingleItem(updatedItem); // newly added saveSingleItem call
                return updatedItem;
            }
            return item;
        });
    }
    
    addVendorField(event) {
        const rowId = event.target.dataset.rowid;
    
        this.orderItems = this.orderItems.map(item => {
            if (item.Id === rowId) {
                return { ...item, vendorInputs: [...item.vendorInputs, ''] };
            }
            return item;
        });
    }
    

}