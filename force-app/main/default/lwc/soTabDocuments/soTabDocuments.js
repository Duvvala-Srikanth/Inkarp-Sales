import { LightningElement, api, track } from 'lwc';
import getInstallationFiles from '@salesforce/apex/SalesOrderManagerCtrl.getInstallationFiles';

const INSTALL_OPTIONS = [
    { label: 'Pending',   value: 'Pending' },
    { label: 'Installed', value: 'Installed' }
];

export default class SoTabDocuments extends LightningElement {
    @api fieldConfig   = [];
    @api isLocked      = false;
    @api soRecord;
    @api approvalState;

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

    _orderItems = [];
    @api
    set orderItems(val) {
        this._orderItems = Array.isArray(val) ? val : [];
        if (this._orderItems.length) this._loadFiles();
    }
    get orderItems() { return this._orderItems; }

    @track _changedItems   = {};
    @track _tick           = 0;
    @track _filesByItem    = {};
    @track showUploadModal = false;
    @track _uploadItemId   = null;
    @track _uploadItemName = '';

    get installOptions() { return INSTALL_OPTIONS; }

    // ── Load installation files from Apex ─────────────────────────────────────
    _loadFiles() {
        const ids = this._orderItems.map(i => i.Id);
        if (!ids.length) return;
        getInstallationFiles({ orderItemIds: ids })
            .then(data => {
                const byItem = {};
                (data || []).forEach(f => {
                    if (!byItem[f.itemId]) byItem[f.itemId] = [];
                    byItem[f.itemId].push({
                        id:      f.id,
                        title:   f.title,
                        viewUrl: '/lightning/r/ContentDocument/' + f.id + '/view'
                    });
                });
                this._filesByItem = byItem;
                this._tick += 1;
            })
            .catch(() => {});
    }

    // ── Installation table rows ───────────────────────────────────────────────
    get tableRows() {
        this._tick; // reactive dependency
        return this._orderItems.map((item, idx) => {
            const live      = { ...item, ...(this._changedItems[item.Id] || {}) };
            const installed = live.Installation_Status__c === 'Installed';
            const files     = this._filesByItem[item.Id] || [];
            return {
                key:           item.Id,
                rowNum:        idx + 1,
                productName:   item.Product_Name__c || item.OrderItemNumber || '—',
                brand:         item.Brand__c || '',
                qty:           item.Quantity,
                installStatus: live.Installation_Status__c || '',
                installed,
                badge:    installed ? 'pill pill--installed' : 'pill pill--pending',
                files,
                hasFiles: files.length > 0
            };
        });
    }
    get hasRows() { return this.tableRows.length > 0; }

    // ── Installation status change ────────────────────────────────────────────
    handleInstallChange(event) {
        this._applyItem(event.currentTarget.dataset.itemId,
            'Installation_Status__c', event.detail.value);
    }

    _applyItem(itemId, field, value) {
        if (!itemId) return;
        if (!this._changedItems[itemId]) this._changedItems[itemId] = { Id: itemId };
        this._changedItems[itemId] = { ...this._changedItems[itemId], [field]: value };
        this._changedItems = { ...this._changedItems };
        this._tick += 1;
    }

    // ── File upload modal ─────────────────────────────────────────────────────
    handleAttachFiles(event) {
        this._uploadItemId   = event.currentTarget.dataset.itemId;
        this._uploadItemName = event.currentTarget.dataset.itemName;
        this.showUploadModal = true;
    }

    handleUploadFinished() {
        this._loadFiles(); // refresh file list after upload
    }

    handleCloseUpload() {
        this.showUploadModal = false;
        this._uploadItemId   = null;
        this._uploadItemName = '';
    }

    // ── Save ──────────────────────────────────────────────────────────────────
    @api
    handleSave() {
        const errors = [];
        this._orderItems.forEach(item => {
            const live = { ...item, ...(this._changedItems[item.Id] || {}) };
            const name = live.Product_Name__c || live.OrderItemNumber || item.Id;
            if (!live.Installation_Status__c)
                errors.push(`${name}: Installation Status is required`);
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
            detail: { fieldMap: null, itemList },
            bubbles: true, composed: true
        }));
        // State cleared by isReadOnly setter on parent confirmation, not here.
    }
}