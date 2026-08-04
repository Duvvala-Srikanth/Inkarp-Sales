import { LightningElement, wire, track, api } from 'lwc';
import { ShowToastEvent }    from 'lightning/platformShowToastEvent';
import { getRecord }         from 'lightning/uiRecordApi';
import getTabConfigs         from '@salesforce/apex/SalesOrderManagerCtrl.getTabConfigs';
import getFieldConfigs       from '@salesforce/apex/SalesOrderManagerCtrl.getFieldConfigs';
import getSalesOrder         from '@salesforce/apex/SalesOrderManagerCtrl.getSalesOrder';
import getOrderItems         from '@salesforce/apex/SalesOrderManagerCtrl.getOrderItems';
import getFocItems           from '@salesforce/apex/SalesOrderManagerCtrl.getFocItems';
import getApprovalState      from '@salesforce/apex/SalesOrderManagerCtrl.getApprovalState';
import getBomFieldSetColumns  from '@salesforce/apex/SalesOrderManagerCtrl.getBomFieldSetColumns';
import saveOrderFields       from '@salesforce/apex/SalesOrderManagerCtrl.saveOrderFields';
import saveOrderItems        from '@salesforce/apex/SalesOrderManagerCtrl.saveOrderItems';
import getOwnerFields        from '@salesforce/apex/SalesOrderManagerCtrl.getOwnerFields';
import getPrimaryContact     from '@salesforce/apex/SalesOrderManagerCtrl.getPrimaryContact';

const WATCHED_FIELDS = ['Order.Status'];
const BOM_TAB_KEY    = 'BOM'; // always read-only

// Payment fields whose mandatory status depends on Payment_Status_SO__c.
// soTabSummary.handleSave() already validates these conditionally — skipping
// them in the orchestrator prevents false positives (e.g. Follow-up Date
// being required even when status is "Received").
const PAYMENT_CONDITIONAL_FIELDS = new Set([
    'Payment_Followup_Date__c',
    'Collection_Target_Date__c',
    'Amount_Received__c'
]);

export default class SalesOrderManager extends LightningElement {
    @api recordId;

    @track tabConfigs        = [];
    @track fieldConfigsByTab = {};
    @track soRecord;
    @track orderItems        = [];
    @track focItems          = [];
    @track approvalState;
    @track bomColumns        = [];
    @track loading           = true;
    @track _dataLoading      = true;  // covers record data fetch + save/reload cycles
    @track loadError         = null;
    @track enhancedTabs      = [];
    @track _editMode         = false;
    @track _activeTabKey     = ''; // which step is selected in the path

    @track hasError          = false;

    // ── Derived ───────────────────────────────────────────────────────────────

    get recordNumber() { return this.soRecord?.OrderNumber || '—'; }

    get isViewMode() { return !this._editMode; }

    // The tab key that matches the record's CURRENT saved Status
    get _currentStatusTabKey() {
        const match = (this.tabConfigs || []).find(t => t.statusValue === this.soRecord?.Status);
        return match ? match.tabKey : (this.tabConfigs[0]?.tabKey || '');
    }

    // Currently selected step in the path (may differ from saved Status when navigating)
    get currentStep() { return this._activeTabKey || this._currentStatusTabKey; }

    // Tab config for the currently active step
    get _activeTabConfig() {
        return (this.tabConfigs || []).find(t => t.tabKey === this.currentStep);
    }

    // BOM tab index
    get _bomTabIdx() {
        return (this.tabConfigs || []).findIndex(
            t => t.tabKey === BOM_TAB_KEY || (t.componentName || '').toLowerCase().includes('bom')
        );
    }

    // Index of Procurement (Logistics) tab — BOM locks after Profitability (one before Procurement)
    get _procurementTabIdx() {
        return (this.tabConfigs || []).findIndex(
            t => (t.componentName || '').toLowerCase().includes('logistics') ||
                 (t.tabKey || '').toLowerCase().includes('logistics') ||
                 (t.tabKey || '').toLowerCase() === 'procurement'
        );
    }

    // BOM is read-only once the record status has reached or passed Procurement stage
    get _bomIsLocked() {
        const procIdx = this._procurementTabIdx;
        if (procIdx < 0) return false; // can't find Procurement tab — don't lock
        return this._currentStatusIdx >= procIdx;
    }

    // Hide Edit button only when on BOM AND BOM is locked
    get isCurrentTabReadOnly() {
        const onBom = this.currentStep === BOM_TAB_KEY ||
            (this.tabConfigs || []).find(t => t.tabKey === this.currentStep &&
                (t.componentName || '').toLowerCase().includes('bom'));
        return !!(onBom && this._bomIsLocked);
    }

    // Index helpers
    get _currentStatusIdx() {
        return (this.tabConfigs || []).findIndex(t => t.statusValue === this.soRecord?.Status);
    }
    get _activeStepIdx() {
        return (this.tabConfigs || []).findIndex(t => t.tabKey === this.currentStep);
    }

    get isLastStep() {
        return this._activeStepIdx === (this.tabConfigs || []).length - 1;
    }

    // Always enabled — user can select any future step and mark complete to jump there
    get isMarkCompleteDisabled() {
        return false;
    }

    // ── Edit / Cancel ─────────────────────────────────────────────────────────

    handleEditClick() {
        this._editMode = true;
        this.buildEnhancedTabs();
    }

    handleCancelClick() {
        this._editMode = false;
        this.buildEnhancedTabs();
    }

    // ── Save button (in edit mode) ────────────────────────────────────────────
    // Calls save() on the active tab component via the soTabHost public method
    handleSaveClick() {
        // Force the currently focused input to commit its value before the tab save
        // handler reads draft state. This prevents the last edited field from being
        // dropped when the user clicks Save directly without tabbing out first.
        try {
            const activeEl = this.template.activeElement || document.activeElement;
            if (activeEl && typeof activeEl.blur === 'function') {
                activeEl.blur();
            }
        } catch (e) {
            // no-op
        }

        const host = this.template.querySelector('c-so-tab-host');
        if (host && typeof host.save === 'function') {
            // Defer one tick so blur/onchange handlers can flush pending values
            // before the child tab builds its save payload.
            window.requestAnimationFrame(() => host.save());
        } else {
            // Fallback: fire tabsave with empty map (advances stage only)
            this.handleTabSave({ detail: { fieldMap: {} } });
        }
    }

    // ── Mark as Complete ──────────────────────────────────────────────────────
    // Validates required fields for the CURRENT tab using fieldConfigsByTab +
    // soRecord directly — no DOM querying, no edit mode needed.
    //
    // Why not host.save() / edit mode:
    //   Setting _editMode=true and calling host.save() in the same tick means LWC
    //   hasn't re-rendered yet. The tab still shows read-only spans, not inputs, so
    //   reportValidity() finds nothing and tabsave fires immediately with no checks.
    //
    // This approach checks the live record data against the CMT field config, which
    // is reliable regardless of render state.
    handleMarkComplete() {
        const tabs       = this.tabConfigs || [];
        const currentIdx = this._currentStatusIdx;
        const activeIdx  = this._activeStepIdx;

        // Determine target status
        let targetStatus;
        if (activeIdx > currentIdx) {
            const activeTab = tabs.find(t => t.tabKey === this.currentStep);
            targetStatus = activeTab?.statusValue;
        } else {
            const nextTab = tabs[currentIdx + 1];
            targetStatus  = nextTab?.statusValue || null;
        }

        if (!targetStatus) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Already at final stage', message: '', variant: 'info'
            }));
            return;
        }

        // ── Validate required fields in the current stage tab ─────────────────
        // Check fieldConfigsByTab for isMandatory=true fields and verify soRecord
        // has a non-empty value for each one.
        const currentTabKey = tabs[currentIdx]?.tabKey;
        const fields        = (this.fieldConfigsByTab[currentTabKey] || []);
        const host          = this.template.querySelector('c-so-tab-host');
        const draftValues   = (host && typeof host.getDraftValues === 'function') ? (host.getDraftValues() || {}) : {};
        const rec           = { ...(this.soRecord || {}), ...draftValues };

        const missing = fields.filter(f => {
            if (!f.isMandatory || f.isReadOnly) return false;
            // OrderItem fields are validated by the tab's handleSave() — skip here
            if (f.objectName && f.objectName !== 'Order') return false;
            // Payment-conditional fields — soTabSummary.handleSave() handles these
            if (PAYMENT_CONDITIONAL_FIELDS.has(f.fieldApiName)) return false;
            // Skip fields whose visibility condition is not currently met
            if (!this._isFieldVisibleForRecord(f, rec)) return false;
            // Resolve dot-path (e.g. Account.Name)
            const val = String(f.fieldApiName).split('.')
                .reduce((obj, k) => (obj != null ? obj[k] : null), rec);
            return val === null || val === undefined || val === '' || val === false;
        });

        if (missing.length > 0) {
            const labels = missing.map(f => f.label || f.fieldApiName).join(', ');
            this.dispatchEvent(new ShowToastEvent({
                title:   'Required fields missing',
                message: `Please fill in: ${labels}`,
                variant: 'warning',
                mode:    'sticky'
            }));
            return;
        }

        // All required fields are filled — advance status directly
        this._advanceStatus(targetStatus, draftValues);
    }

    async _advanceStatus(newStatus, extraFields) {
        try {
            const mergedMap = { ...extraFields, Status: newStatus };
            await saveOrderFields({
                orderId:      this.recordId,
                fieldMapJson: JSON.stringify(mergedMap)
            });
            await this.loadRecordData();
            this._editMode         = false;
            this._saveFieldsOnly   = false;
            // Snap path step to the newly reached status tab
            this._activeTabKey = this._currentStatusTabKey;
            this.buildEnhancedTabs();
            this.dispatchEvent(new ShowToastEvent({
                title: 'Stage Advanced',
                message: `Moved to ${newStatus}`,
                variant: 'success'
            }));
        } catch (e) {
            const msg = e?.body?.message || 'Failed to advance stage';
            this.dispatchEvent(new ShowToastEvent({ title: 'Error', message: msg, variant: 'error' }));
        }
    }

    // ── Path step change (lightning-progress-indicator onchange) ─────────────
    handleStepChange(event) {
        // lightning-progress-indicator fires detail directly or detail.value depending on version
        const clickedValue = event.detail?.value ?? event.detail;
        if (!clickedValue || clickedValue === this._activeTabKey) return;
        if (this._editMode) this._editMode = false;
        this._activeTabKey = clickedValue;
        this.buildEnhancedTabs();
    }

    // Custom path step click handler (for our own path implementation)
    handlePathClick(event) {
        const clickedValue = event.currentTarget.dataset.value;
        if (!clickedValue || clickedValue === this._activeTabKey) return;
        if (this._editMode) this._editMode = false;
        this._activeTabKey = clickedValue;
        this.buildEnhancedTabs();
    }

    // ── Wire ──────────────────────────────────────────────────────────────────

    @wire(getRecord, { recordId: '$recordId', fields: WATCHED_FIELDS })
    wiredStatus({ data }) {
        if (!data) return;
        const newStatus = data.fields?.Status?.value;
        // Only reload on an actual Status change — NOT on first load.
        // connectedCallback already handles the initial load; reacting here too
        // causes two simultaneous fetches that can race and overwrite each other.
        if (newStatus && this.soRecord && newStatus !== this.soRecord.Status) {
            this.loadRecordData().then(() => this.buildEnhancedTabs());
        }
    }

    @wire(getBomFieldSetColumns)
    wiredBomColumns({ data }) { if (data) this.bomColumns = data; }

    @wire(getTabConfigs)
    wiredTabs({ data, error }) {
        if (data) {
            this.tabConfigs = data;
            this.loadAllFieldConfigs();
        } else if (error) {
            console.error('getTabConfigs error', error);
            this.loading = false;
        }
    }

    // ── Data loading ──────────────────────────────────────────────────────────

    connectedCallback() {
        Promise.resolve().then(() => this.loadRecordData().then(() => this.buildEnhancedTabs()));
    }

    _loadInFlight = false;

    async loadRecordData() {
        if (!this.recordId) return;
        // Guard against concurrent loads (wiredStatus + connectedCallback race)
        if (this._loadInFlight) return;
        this._loadInFlight = true;
        this._dataLoading  = true;
        try {
            const [orders, items, foc, approval] = await Promise.all([
                getSalesOrder({ orderId: this.recordId }),
                getOrderItems({ orderId: this.recordId }),
                getFocItems({ orderId: this.recordId }),
                getApprovalState({ orderId: this.recordId })
            ]);
            let order = orders && orders.length ? orders[0] : null;
            if (order?.Quote?.OwnerId) {
                try {
                    const ownerFields = await getOwnerFields({ ownerId: order.Quote.OwnerId });
                    if (ownerFields) {
                        order = { ...order, Quote: { ...order.Quote, Owner: ownerFields } };
                    }
                } catch (ownerErr) {
                    console.warn('getOwnerFields failed — Branch/Region will not pre-populate', ownerErr);
                }
            }
            if (order?.Quote?.OpportunityId) {
                try {
                    const primaryContact = await getPrimaryContact({ opportunityId: order.Quote.OpportunityId });
                    if (primaryContact && Object.keys(primaryContact).length) {
                        order = {
                            ...order,
                            Quote: {
                                ...order.Quote,
                                Opportunity: { PrimaryContact: primaryContact }
                            }
                        };
                    }
                } catch (contactErr) {
                    console.warn('getPrimaryContact failed — End User details will not pre-populate', contactErr);
                }
            }
            // Inject backward-compat aliases so CMT records using old field names still render.
            // Order fields are Bill_to_GST__c / Ship_to_GST__c; old CMT records may say Billing_GST__c / Shipping_GST__c.
            if (order) {
                order = {
                    ...order,
                    Billing_GST__c:  order.Bill_to_GST__c  ?? order.Billing_GST__c,
                    Shipping_GST__c: order.Ship_to_GST__c ?? order.Shipping_GST__c
                };
            }
            this.soRecord      = order;
            this.orderItems    = items    || [];
            this.focItems      = foc      || [];
            this.approvalState = approval || null;
        } catch (e) {
            console.error('Data load error', e);
            this.loadError = e?.body?.message || e?.message || 'Unknown error loading record.';
        } finally {
            this._loadInFlight = false;
            this._dataLoading  = false;
        }
    }

    async loadAllFieldConfigs() {
        const keys = (this.tabConfigs || []).map(t => t.tabKey);
        const results = await Promise.all(
            keys.map(k =>
                getFieldConfigs({ tabKey: k })
                    .then(r => ({ k, r: r || [] }))
                    .catch(() => ({ k, r: [] }))
            )
        );
        const map = {};
        results.forEach(({ k, r }) => { map[k] = r; });
        this.fieldConfigsByTab = map;
        console.log('Field configs by tab:', JSON.stringify(this.fieldConfigsByTab, null, 2));
        
        // Default active tab = current status tab
        if (!this._activeTabKey) this._activeTabKey = this._currentStatusTabKey;
        this.buildEnhancedTabs();
        this.loading = false;
    }

    // ── Path steps — both for lightning-progress-indicator and custom path ──────

    get pathSteps() {
        return (this.tabConfigs || []).map(t => ({
            value: t.tabKey,
            label: t.label
        }));
    }

    get customPathSteps() {
        const tabs          = this.tabConfigs || [];
        const statusIdx     = this._currentStatusIdx;
        const activeKey     = this.currentStep;

        return tabs.map((t, idx) => {
            const isActive   = t.tabKey === activeKey;
            const isComplete = idx < statusIdx;
            const isCurrent  = idx === statusIdx;
            const isFuture   = idx > statusIdx;

            let cls = 'c-path-step';
            if (isActive && isComplete)  cls += ' c-path-step--active c-path-step--complete';
            else if (isActive && isCurrent) cls += ' c-path-step--active c-path-step--current';
            else if (isActive && isFuture)  cls += ' c-path-step--active c-path-step--future-sel';
            else if (isComplete)         cls += ' c-path-step--complete';
            else if (isCurrent)          cls += ' c-path-step--current';
            else                         cls += ' c-path-step--future';

            return {
                value:      t.tabKey,
                label:      t.label,
                cssClass:   cls,
                showTick:   isComplete && !isActive,
                isActive,
                isComplete,
                isCurrent,
                isFuture
            };
        });
    }

    // ── Tab state ─────────────────────────────────────────────────────────────

    buildEnhancedTabs() {
        const ok = s => !s || s === 'Approved' || s === 'Not Required';
        const gateOpen = (approval) => {
            if (!approval) return true;
            const focOk = Array.isArray(approval.focStatuses) ? approval.focStatuses.every(ok) : true;
            return ok(approval.commissionStatus) && ok(approval.marginStatus) && focOk;
        };

        const activeKey = this.currentStep;

        this.enhancedTabs = (this.tabConfigs || []).map(t => {
            const isActiveTab      = t.tabKey === activeKey;
            const locked           = t.gateRequired ? !gateOpen(this.approvalState) : false;
            // BOM is read-only only once Procurement stage is reached
            const isBomTab         = t.tabKey === BOM_TAB_KEY || (t.componentName || '').toLowerCase().includes('bom');
            const effectiveReadOnly = (isBomTab && this._bomIsLocked) ? true : !this._editMode;
            return {
                ...t,
                fields:           this.fieldConfigsByTab[t.tabKey] || [],
                locked,
                effectiveReadOnly,
                isActiveTab,
                tabPanelClass: isActiveTab ? 'slds-show' : 'slds-hide'
            };
        });
    }

    // ── Gate conditions for Completed tab ─────────────────────────────────────

    get gateConditions() {
        const rec   = this.soRecord    || {};
        const items = this.orderItems  || [];
        const appr  = this.approvalState || {};
        const ok    = s => !s || s === 'Approved' || s === 'Not Required';
        return [
            { label: 'Payment fully received',          met: rec.Payment_Status_SO__c === 'Received',                                          errorMsg: `Current: ${rec.Payment_Status_SO__c || 'Not set'}` },
            { label: 'All line items fully dispatched', met: items.length > 0 && items.every(i => i.Dispatch_Status__c === 'Fully Dispatched'), errorMsg: 'One or more items not fully dispatched' },
            { label: 'All line items installed',        met: items.length > 0 && items.every(i => i.Installation_Status__c === 'Installed'),    errorMsg: 'One or more items not marked as installed' },
            { label: 'No pending quantity',             met: !items.some(i => (parseFloat(i.Pending_Quantity__c) || 0) > 0),                   errorMsg: 'Pending quantities still exist' },
            { label: 'No pending approvals',            met: ok(appr.commissionStatus) && ok(appr.marginStatus),                               errorMsg: `Commission: ${appr.commissionStatus || 'N/A'} | Margin: ${appr.marginStatus || 'N/A'}` }
        ];
    }

    // ── tabsave event — fired by child tab Save buttons ───────────────────────
    // This saves field changes only, does NOT advance status

    // ── Visibility check against a plain data record ────────────────────────
    // Mirrors soFieldRenderer.isVisible logic so validation skips fields that
    // are currently hidden (e.g. Freight Forwarder fields when PO Terms ≠ FOB,
    // CAD banking when Payment Terms ≠ CAD).
    _isFieldVisibleForRecord(f, rec) {
        const ctrl = f.visibilityConditionField;
        if (!ctrl) return true;
        const cv      = f.visibilityConditionValue || '';
        const current = String(ctrl).split('.')
            .reduce((obj, k) => (obj != null ? obj[k] : null), rec);
        const curStr  = (current == null) ? '' : String(current).trim();
        const vUp     = cv.trim().toUpperCase();

        if (vUp === 'NOT_BLANK' || vUp === '!BLANK')
            return curStr !== '' && current !== false && current != null;
        if (cv.startsWith('!='))
            return curStr !== cv.slice(2).trim();
        if (cv.startsWith('>'))
            return parseFloat(current) > parseFloat(cv.slice(1).trim());
        if (cv.startsWith('<'))
            return parseFloat(current) < parseFloat(cv.slice(1).trim());
        if (cv.includes('|')) {
            return cv.split('|').map(s => s.trim()).includes(curStr);
        }
        return curStr === cv.trim();
    }

    async handleTabSave(event) {
        const { fieldMap, itemList, _refreshOnly, _autoSeed } = event.detail || {};

        // Auto-seed: Quote/Account values persisted on first load — no validation, no toast
        if (_autoSeed) {
            if (!fieldMap || !Object.keys(fieldMap).length) return;
            this._dataLoading = true;
            try {
                await saveOrderFields({ orderId: this.recordId, fieldMapJson: JSON.stringify(fieldMap) });
                await this.loadRecordData();
                this.buildEnhancedTabs();
            } catch (e) {
                console.warn('Auto-seed save failed', e);
            } finally {
                this._dataLoading = false;
            }
            return;
        }

        // ── Validate ALL tabs from Tab 1 up to the currently active tab ──────
        // This prevents skipping required fields by navigating to a future tab
        // and saving there without completing earlier tabs.
        // We merge the incoming fieldMap (unsaved changes) with soRecord so the
        // check reflects what would be saved, not just what's already on the record.
        if (!_refreshOnly) {
            const tabs       = this.tabConfigs || [];
            const activeIdx  = tabs.findIndex(t => t.tabKey === this._activeTabKey);
            const rec        = { ...(this.soRecord || {}), ...(fieldMap || {}) };

            const allMissing = [];
            for (let i = 0; i <= activeIdx; i++) {
                const tabKey = tabs[i]?.tabKey;
                if (!tabKey) continue;
                const fields = this.fieldConfigsByTab[tabKey] || [];
                fields.forEach(f => {
                    if (!f.isMandatory || f.isReadOnly) return;
                    // OrderItem-level fields are validated by the specialised tab's own
                    // handleSave() — skip them here to avoid reading them from the
                    // Order record where they don't exist (always null → false positive).
                    if (f.objectName && f.objectName !== 'Order') return;
                    // Payment-conditional fields are only mandatory depending on Payment Status —
                    // soTabSummary.handleSave() already enforces the correct conditional logic.
                    if (PAYMENT_CONDITIONAL_FIELDS.has(f.fieldApiName)) return;
                    // Skip fields whose visibility condition is not currently met
                    // (e.g. Freight Forwarder fields when PO Terms ≠ FOB)
                    if (!this._isFieldVisibleForRecord(f, rec)) return;
                    const val = String(f.fieldApiName).split('.')
                        .reduce((obj, k) => (obj != null ? obj[k] : null), rec);
                    if (val === null || val === undefined || val === '' || val === false) {
                        allMissing.push(`[${tabs[i].label}] ${f.label || f.fieldApiName}`);
                    }
                });
            }

            if (allMissing.length > 0) {
                this.dispatchEvent(new ShowToastEvent({
                    title:   'Required fields missing',
                    message: allMissing.slice(0, 5).join(' · ') + (allMissing.length > 5 ? ` (+${allMissing.length - 5} more)` : ''),
                    variant: 'warning',
                    mode:    'sticky'
                }));
                return; // block save — do NOT advance
            }
        }

        this._dataLoading = true;
        try {
            if (!_refreshOnly) {
                const mergedFieldMap = { ...(fieldMap || {}) };
                if (Object.keys(mergedFieldMap).length > 0) {
                    await saveOrderFields({
                        orderId:      this.recordId,
                        fieldMapJson: JSON.stringify(mergedFieldMap)
                    });
                }
                if (Array.isArray(itemList) && itemList.length > 0) {
                    await saveOrderItems({ itemListJson: JSON.stringify(itemList) });
                }
            }
            await this.loadRecordData();
            this._editMode = false;
            this.buildEnhancedTabs();
            if (!_refreshOnly) {
                this.dispatchEvent(new ShowToastEvent({
                    title:   'Saved',
                    message: 'Record updated successfully.',
                    variant: 'success'
                }));
            }
        } catch (e) {
            this._dataLoading = false;
            const msg = e?.body?.message || 'Save failed';
            this.dispatchEvent(new ShowToastEvent({ title: 'Error saving', message: msg, variant: 'error' }));
        }
    }

    handleTabError(event) {
        const msg = event.detail?.message || 'Validation error';
        this.dispatchEvent(new ShowToastEvent({
            title:   'Required fields missing',
            message: msg,
            variant: 'warning'
        }));
    }
}