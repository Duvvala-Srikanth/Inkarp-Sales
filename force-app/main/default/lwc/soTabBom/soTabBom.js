import { LightningElement, api, track } from 'lwc';

const CURRENCY_COLS = new Set([
    'UnitPrice', 'ListPrice', 'TotalPrice', 'Total_Price__c',
    'Unit_Sales_Price__c', 'SubTotal__c', 'Grand_Total__c',
    'Pending_Amount__c', 'INR_Value__c'
]);

const fmtCurrency = (val) => {
    const n = parseFloat(val);
    if (isNaN(n)) return '—';
    return n.toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
};

export default class SoTabBom extends LightningElement {
    @api fieldConfig  = [];
    @api soRecord;
    @api isLocked     = false;
    @api isReadOnly   = false;
    @api approvalState;
    @api orderItems   = [];
    @api bomColumns   = [];  // now driven by Apex hardcoded list, not FieldSet

    @track _changedFields = {};

    get isBomLocked() { return !!this.isReadOnly; }
    get hasColumns()  { return Array.isArray(this.bomColumns) && this.bomColumns.length > 0; }
    get hasItems()    { return Array.isArray(this.orderItems) && this.orderItems.length > 0; }

    get displayRows() {
        const cols = Array.isArray(this.bomColumns) ? this.bomColumns : [];
        const rows = Array.isArray(this.orderItems) ? this.orderItems : [];

        return rows.map((r, idx) => ({
            key:    r.Id || String(idx),
            rowNum: idx + 1,
            cells:  cols.map(c => {
                const raw = r[c.fieldApiName];
                const val = (raw === null || raw === undefined || raw === '') ? '—'
                          : CURRENCY_COLS.has(c.fieldApiName) ? fmtCurrency(raw)
                          : String(raw);
                return { key: c.fieldApiName, value: val };
            })
        }));
    }

    handleFieldChange(event) {
        const { apiName, value } = event.detail || {};
        if (apiName) this._changedFields = { ...this._changedFields, [apiName]: value };
    }

    handleSave() {
        this.dispatchEvent(new CustomEvent('tabsave', {
            detail: { fieldMap: { ...this._changedFields } },
            bubbles: true, composed: true
        }));
        this._changedFields = {};
    }

    handleTabSave(event) {
        this.dispatchEvent(new CustomEvent('tabsave', {
            detail: event.detail,
            bubbles: true,
            composed: true
        }));
    }
}