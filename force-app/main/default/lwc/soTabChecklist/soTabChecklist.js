import { LightningElement, api, track } from 'lwc';

const fmtDate = (d) => {
    if (!d) return '';
    try { return new Date(d).toLocaleDateString('en-IN', { day:'2-digit', month:'short', year:'numeric' }); }
    catch(e) { return d; }
};

export default class SoTabChecklist extends LightningElement {
    @api fieldConfig   = [];
    @api soRecord;
    @api isLocked      = false;
    _isReadOnly = false;
    @api
    get isReadOnly() { return this._isReadOnly; }
    set isReadOnly(val) {
        this._isReadOnly = val;
        if (val) {
            this._changedItems = {};
            this._tick += 1;
        }
    }
    @api approvalState;
    @api orderItems    = [];

    @track _changedItems = {};
    @track _tick = 0;

    get hasItems() { return (this.orderItems || []).length > 0; }

    // Billing plan picklist options — verify these match your org picklist
    get billingPlanOptions() {
        return [
            { label: 'Full',    value: 'Full' },
            { label: 'Partial', value: 'Partial' }
        ];
    }

    // Dispatch status options — verify these match your org picklist
    get pendingReasonOptions() {
        return [
            { label: 'Sales Person Hold',                  value: 'Sales Person Hold' },
            { label: 'Customer Not Ready',                 value: 'Customer Not Ready' },
            { label: 'Stock Not Available',                value: 'Stock Not Available' },
            { label: 'Order Yet to be placed to principal',value: 'Order Yet to be placed to principal' },
            { label: 'Order Placed to Principal',          value: 'Order Placed to Principal' },
            { label: 'Credit Lock',                        value: 'Credit Lock' }
        ];
    }

    get dispatchOptions() {
        return [
            { label: 'Pending',               value: 'Pending' },
            { label: 'Partially Dispatched',  value: 'Partially Dispatched' },
            { label: 'Fully Dispatched',       value: 'Fully Dispatched' }
        ];
    }

    get tableRows() {
        this._tick; // reactive dependency
        const items   = Array.isArray(this.orderItems) ? this.orderItems : [];
        const changed = this._changedItems;

        return items.map((item, idx) => {
            const live = { ...item, ...(changed[item.Id] || {}) };

            const inStock      = live.Inventory_Status__c === 'Stock';
            const isPartial    = live.Plan_for_Billing__c === 'Partial';
            const isDispatched = live.Dispatch_Status__c === 'Partially Dispatched'
                              || live.Dispatch_Status__c === 'Fully Dispatched';
            const pendingQty   = parseFloat(live.Pending_Quantity__c) || 0;
            const hasPending   = pendingQty > 0;

            let dispatchBadge = 'pill pill--pending';
            if (live.Dispatch_Status__c === 'Fully Dispatched')      dispatchBadge = 'pill pill--full';
            else if (live.Dispatch_Status__c === 'Partially Dispatched') dispatchBadge = 'pill pill--partial';

            return {
                key:           item.Id,
                rowNum:        idx + 1,
                productName:   live.Product_Name__c || live.OrderItemNumber || '—',
                brand:         live.Brand__c || '',
                qty:           live.Quantity,
                // Billing plan
                billingPlan:        live.Plan_for_Billing__c || '',
                plannedBillingQty:  live.Planned_Billed_Quantity__c || '',
                pendingQty,
                pendingQtyRaw:      live.Pending_Quantity__c || '',
                pendingReason:      live.Pending_Reason__c || '',
                pendingReasonOptions: this.pendingReasonOptions,
                // Dispatch
                dispatchStatus:     live.Dispatch_Status__c || '',
                invoiceNumber:      live.Invoice_Number__c || '',
                trackingUrl:        live.Shipment_Tracking_URL__c || '',
                trackingUrlDisplay: live.Shipment_Tracking_URL__c || '',
                // Flags
                inStock,
                isPartial,
                isDispatched,
                hasPending,
                dispatchBadge,
                // Options passed to template
                billingPlanOptions: this.billingPlanOptions,
                dispatchOptions:    this.dispatchOptions
            };
        });
    }

    _apply(itemId, field, value) {
        if (!itemId) return;
        if (!this._changedItems[itemId]) this._changedItems[itemId] = { Id: itemId };
        this._changedItems[itemId] = { ...this._changedItems[itemId], [field]: value };
        this._changedItems = { ...this._changedItems };
        this._tick += 1;
    }

    handleBillingPlanChange(event) {
        this._apply(event.currentTarget.dataset.itemId, 'Plan_for_Billing__c', event.detail.value);
    }
    handlePlannedQtyChange(event) {
        this._apply(event.currentTarget.dataset.itemId, 'Planned_Billed_Quantity__c', event.detail.value ?? event.target.value);
    }
    handlePendingQtyChange(event) {
        const val = event.detail.value ?? event.target.value;
        this._apply(event.currentTarget.dataset.itemId, 'Pending_Quantity__c', val);
    }

    handleReasonChange(event) {
        this._apply(event.currentTarget.dataset.itemId, 'Pending_Reason__c', event.detail.value);
    }
    handleDispatchChange(event) {
        this._apply(event.currentTarget.dataset.itemId, 'Dispatch_Status__c', event.detail.value);
    }
    handleTextChange(event) {
        this._apply(event.currentTarget.dataset.itemId, event.currentTarget.dataset.field, event.detail.value ?? event.target.value);
    }

    @api
    handleSave() {
        const errors = [];
        (this.orderItems || []).forEach(item => {
            const live = { ...item, ...(this._changedItems[item.Id] || {}) };
            const name = live.Product_Name__c || live.OrderItemNumber || item.Id;
            const inStock = live.Inventory_Status__c === 'Stock';

            // Billing plan always mandatory
            if (!live.Plan_for_Billing__c)
                errors.push(`${name}: Planned for Billing is required`);
            if (live.Plan_for_Billing__c === 'Partial' && !live.Planned_Billed_Quantity__c)
                errors.push(`${name}: Planned Billing Qty is required`);
            const pendingQty = parseFloat(live.Pending_Quantity__c) || 0;
            if (pendingQty > 0 && !live.Pending_Reason__c)
                errors.push(`${name}: Reason for Pending is required`);

            // Dispatch mandatory only if in stock
            if (inStock && !live.Dispatch_Status__c)
                errors.push(`${name}: Dispatch Status is required`);
            const dispatched = live.Dispatch_Status__c === 'Partially Dispatched'
                            || live.Dispatch_Status__c === 'Fully Dispatched';
            if (dispatched) {
                if (!live.Invoice_Number__c)
                    errors.push(`${name}: Inkarp Invoice Number is required`);
                if (!live.Shipment_Tracking_URL__c)
                    errors.push(`${name}: Shipment Tracking URL is required`);
            }
        });

        if (errors.length) {
            this.dispatchEvent(new CustomEvent('taberror', {
                detail: { message: errors.join(' · ') },
                bubbles: true, composed: true
            }));
            return;
        }

        const itemList = Object.keys(this._changedItems).length
            ? Object.values(this._changedItems) : null;
        if (!itemList) return;

        this.dispatchEvent(new CustomEvent('tabsave', {
            detail: { itemList }, bubbles: true, composed: true
        }));
        // State cleared by isReadOnly setter on parent confirmation, not here.
    }
}