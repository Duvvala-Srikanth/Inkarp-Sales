import { LightningElement, api, track } from 'lwc';

const fmtDate = (d) => {
    if (!d) return '';
    try { return new Date(d).toLocaleDateString('en-IN', { day:'2-digit', month:'short', year:'numeric' }); }
    catch(e) { return d; }
};

export default class SoTabLogistics extends LightningElement {
    @api fieldConfig   = [];
    @api soRecord;
    @api isLocked      = false;
    _isReadOnly = false;
    @api
    get isReadOnly() { return this._isReadOnly; }
    set isReadOnly(val) {
        this._isReadOnly = val;
        if (val) {
            // Parent signalled success (save) or cancel — discard pending changes
            this._changedOrder = {};
            this._changedItems = {};
            this._tick += 1;
        }
    }
    @api approvalState;
    @api orderItems    = [];

    @track _changedOrder = {};
    @track _changedItems = {};
    @track _tick = 0; // increments on every item change to force tableRows re-evaluation

    get liveOrder() {
        return { ...(this.soRecord || {}), ...(this._changedOrder || {}) };
    }

    @api
    getDraftValues() {
        return { ...(this._changedOrder || {}) };
    }

    // ── Check if any item is Non-Stock — drives Order Principal / OC / Tentative columns ──
    get hasNoStockItem() {
        // eslint-disable-next-line no-unused-expressions
        this._tick; // re-evaluate when item changes
        return (this.orderItems || []).some(i => {
            const live = { ...i, ...(this._changedItems[i.Id] || {}) };
            return live.Inventory_Status__c === 'Non-Stock';
        });
    }

    // ── Check if any item is Stock — drives Vendor / Tracking URL columns ────
    get hasStockItem() {
        // eslint-disable-next-line no-unused-expressions
        this._tick;
        return (this.orderItems || []).some(i => {
            const live = { ...i, ...(this._changedItems[i.Id] || {}) };
            return live.Inventory_Status__c === 'Stock';
        });
    }

    // ── Table rows ────────────────────────────────────────────────────────────
    get tableRows() {
        // eslint-disable-next-line no-unused-expressions
        this._tick; // reference so LWC re-evaluates when _tick changes
        const items   = Array.isArray(this.orderItems) ? this.orderItems : [];
        const editing = !this.isReadOnly;
        const changed = this._changedItems;

        return items.map((item, idx) => {
            const live        = { ...item, ...(changed[item.Id] || {}) };
            const noStock     = live.Inventory_Status__c === 'Non-Stock';
            const isStock     = live.Inventory_Status__c === 'Stock';
            const orderPlaced = live.Material_Status__c === 'order placed to principal';

            // Inventory Status options
            const invOptions = [
                { label: 'Stock',    value: 'Stock' },
                { label: 'Non-Stock', value: 'Non-Stock' }
            ];
            // Order Status to Principal options (values must match restricted picklist API names)
            const matOptions = [
                { label: 'Order yet to place to principal', value: 'Order yet to place to principal' },
                { label: 'Order placed to principal',       value: 'order placed to principal' },
                { label: 'Received in Stock',               value: 'Received in Stock' }
            ];

            return {
                key:           item.Id,
                rowNum:        idx + 1,
                productName:   item.Product_Name__c || item.OrderItemNumber || '—',
                brand:         item.Brand__c || '—',
                soNumber:      live.SO_Number__c || '—',
                soNumberVal:   live.SO_Number__c || '',
                qty:           item.Quantity,
                // Current live values
                inventoryStatus:  live.Inventory_Status__c || '',
                materialStatus:   live.Material_Status__c  || '',
                ocNumber:         live.Order_OC_Number__c  || '',
                tentativeDate:    fmtDate(live.Tentative_Shipment_Date__c),
                tentativeDateVal: live.Tentative_Shipment_Date__c || '',
                vendor:           live.Vendor__c            || '',
                trackingUrl:      live.Shipment_Tracking_URL__c || '',
                // Flags
                noStock,
                isStock,
                orderPlaced,
                editing,
                // Options
                invOptions,
                matOptions,
                // Badge
                stockBadgeClass: noStock
                    ? 'pill pill--nostock'
                    : live.Inventory_Status__c === 'Stock'
                        ? 'pill pill--stock'
                        : 'pill pill--unknown'
            };
        });
    }

    get hasRows() { return this.tableRows.length > 0; }

    // ── Field change handlers ─────────────────────────────────────────────────
    handleOrderFieldChange(event) {
        const { apiName, value } = event.detail || {};
        if (apiName) this._changedOrder = { ...this._changedOrder, [apiName]: value };
    }

    handleInvChange(event) {
        const itemId = event.currentTarget.dataset.itemId;
        const value  = event.detail.value;
        this._applyItemChange(itemId, 'Inventory_Status__c', value);
        // Reset dependent fields when switching inventory type
        if (value === 'Stock') {
            // Stock: clear Non-Stock-only fields
            this._applyItemChange(itemId, 'Material_Status__c', '');
            this._applyItemChange(itemId, 'Order_OC_Number__c', '');
            this._applyItemChange(itemId, 'Tentative_Shipment_Date__c', '');
        } else if (value === 'Non-Stock') {
            // Non-Stock: clear Stock-only fields
            this._applyItemChange(itemId, 'Vendor__c', '');
            this._applyItemChange(itemId, 'Shipment_Tracking_URL__c', '');
        }
    }

    handleMatChange(event) {
        const itemId = event.currentTarget.dataset.itemId;
        this._applyItemChange(itemId, 'Material_Status__c', event.detail.value);
    }

    handleTextChange(event) {
        const itemId = event.currentTarget.dataset.itemId;
        const field  = event.currentTarget.dataset.field;
        this._applyItemChange(itemId, field, event.detail.value ?? event.target.value);
    }

    _applyItemChange(itemId, field, value) {
        if (!itemId) return;
        if (!this._changedItems[itemId]) this._changedItems[itemId] = { Id: itemId };
        this._changedItems[itemId] = { ...this._changedItems[itemId], [field]: value };
        this._changedItems = { ...this._changedItems };
        this._tick += 1; // force getters that reference _tick to re-evaluate
    }

    // ── Save ──────────────────────────────────────────────────────────────────
    @api
    handleSave() {
        // Validate all mandatory fields
        const errors = [];
        (this.orderItems || []).forEach(item => {
            const live = { ...item, ...(this._changedItems[item.Id] || {}) };
            const name = item.Product_Name__c || item.OrderItemNumber || item.Id;
            if (!live.Inventory_Status__c) errors.push(`${name}: Inventory Status required`);
            if (live.Inventory_Status__c === 'Non-Stock' && !live.Material_Status__c)
                errors.push(`${name}: Order Status to Principal required`);
            if (live.Material_Status__c === 'order placed to principal' && !live.Order_OC_Number__c)
                errors.push(`${name}: OC / Order Number required`);
            if (live.Material_Status__c === 'order placed to principal' && !live.Tentative_Shipment_Date__c)
                errors.push(`${name}: Tentative Shipment Date required`);
        });
        if (errors.length) {
            this.dispatchEvent(new CustomEvent('taberror', {
                detail: { message: errors.join(' · ') },
                bubbles: true, composed: true
            }));
            return;
        }

        const fieldMap = Object.keys(this._changedOrder).length ? { ...this._changedOrder } : null;
        const itemList = Object.keys(this._changedItems).length ? Object.values(this._changedItems) : null;
        if (!fieldMap && !itemList) return;

        this.dispatchEvent(new CustomEvent('tabsave', {
            detail: { fieldMap, itemList }, bubbles: true, composed: true
        }));
        // Do NOT clear _changedItems here. The isReadOnly setter clears state
        // once the parent confirms success (flips isReadOnly back to true).
        // Clearing here caused values to vanish when orchestrator validation failed.
    }
}