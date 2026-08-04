import { LightningElement, api, track } from 'lwc';
import hasMarginCalcPermission        from '@salesforce/customPermission/Inkarp_Margin_Calculation';
import gstUnregistered                from '@salesforce/label/c.GST_Unregistered_Placeholder';
import gstCustomerVisit               from '@salesforce/label/c.GST_CustomerVisit_Converted';
import savePOCContactFields           from '@salesforce/apex/SalesOrderManagerCtrl.savePOCContactFields';

const GST_PLACEHOLDER_VALUES = new Set([gstUnregistered, gstCustomerVisit]);

const HEADER_SECTION    = 'Order reference';
const FINANCIAL_SECTION = 'Financial summary';
const CURRENCY_SYMBOLS  = { INR: '₹', USD: '$', EUR: '€', GBP: '£', JPY: '¥', CHF: 'Fr ' };

// SO body fields pre-populated from Quote — read-only for non-System-Administrators.
// Type_of_Order__c, CurrencyIsoCode, Branch__c, Region__c are now in the header section
// (Is_Read_Only__c = true in CMT), so they don't need to be in this set.
const QUOTE_LOCKED_FIELDS = new Set([
    'Additional_Warranty_Terms__c',
    'Transportation_Charges__c',
    'PQ__c',
    'IQ_OQ__c',
    'Additional_AMC_After_Warranty_Period__c'
]);

// Quote → Order field mapping for pre-population (key = Order field, value = direct Quote field key)
const QUOTE_TO_ORDER_MAP = {
    Additional_Warranty_Terms__c:            'Additional_Warranty_Terms__c',
    Transportation_Charges__c:               'Transportation_Charges__c',
    PQ__c:                                   'PQ__c',
    IQ_OQ__c:                                'IQ_OQ__c',
    Additional_AMC_After_Warranty_Period__c:  'Additional_AMC_After_Warranty_Period__c',
    PoNumber:                                'Po_Number__c',
    PoDate:                                  'PO_Date__c',
    Type_of_Order__c:                        'Quotation_Type__c',
    CurrencyIsoCode:                         'CurrencyIsoCode'
};

// Quote contact fields — Quote has one ContactId; map it to both Bill To and Ship To on the Order
const QUOTE_CONTACT_FIELDS = ['BillToContactId', 'ShipToContactId'];

// Default Order_To__c value when not already set
const DEFAULT_ORDER_TO = 'IIPL';

const fmtNum = (n) => {
    if (n == null) return '—';
    return Number(n).toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
};

// ── Margin calc helpers ────────────────────────────────────────────────────
const toNum  = (v) => { const n = parseFloat(v); return isNaN(n) ? 0 : n; };
const fmtCur = (v, sym) => {
    const n = toNum(v);
    if (n === 0) return '—';
    const s = sym || '₹';
    return s + n.toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
};

// Quote add-on value fields and their labels
const ADDON_VALUES = [
    { label: 'Additional Warranty',    quoteField: 'Additional_Warranty_Terms_Value__c' },
    { label: 'IQ/OQ',                 quoteField: 'Enter_ValueIQOQ__c' },
    { label: 'AMC after Warranty',     quoteField: 'Enter_ValueAMC__c' },
    { label: 'Transportation Charges', quoteField: 'Transportation_Charges_Value__c' },
    { label: 'PQ',                     quoteField: 'Enter_ValuePQ__c' }
];

export default class SoTabSetup extends LightningElement {
    @api fieldConfig   = [];
    @api isLocked      = false;
    @api orderItems    = [];
    @api focItems      = [];

    // Fields that trigger the End User Details Approval flow on IsChanged.
    // We track their pre-seeded values so we can exclude them from saves when
    // the user hasn't actually modified them (pre-population must not trigger approval).
    static _APPROVAL_FIELDS = new Set([
        'End_User_Name__c', 'End_User_Email__c', 'End_User_Department__c',
        'End_User_Contact_Number__c', 'Contact_person_Name__c',
        'Contact_person_Email__c', 'Contact_person_Contact__c'
    ]);
    _contactPreSeeded = {};   // field → value that came from pre-population

    // Prepopulate address + GST from Account when soRecord first arrives and fields are empty
    _soRecord;
    _prepopDone = false;
    @api
    set soRecord(val) {
        this._soRecord = val;
        if (val && !this._prepopDone) {
            this._prepopulateFromAccount(val);
            this._prepopulateFromQuote(val);
            this._prepopDone = true;
            // Capture the seed now — the isReadOnly setter fires synchronously after
            // this and clears _changedFields (wasEditing=true since _isReadOnly starts false).
            // Auto-saving persists the values so subsequent loads show them without a manual save.
            // Contact-seeded fields are excluded from auto-seed to prevent triggering
            // the End User Details Approval flow on pre-population.
            // They are saved only when the user explicitly changes them.
            if (Object.keys(this._changedFields).length) {
                const seedRest = Object.fromEntries(
                    Object.entries(this._changedFields).filter(([k]) => !SoTabSetup._APPROVAL_FIELDS.has(k))
                );
                if (Object.keys(seedRest).length) {
                    Promise.resolve().then(() => {
                        this.dispatchEvent(new CustomEvent('tabsave', {
                            detail: { fieldMap: seedRest, _autoSeed: true },
                            bubbles: true, composed: true
                        }));
                    });
                }
            }
        }
    }
    get soRecord() { return this._soRecord; }

    @api
    getDraftValues() {
        return { ...(this._changedFields || {}) };
    }

    // Copy Quote field values → matching Order fields when Order fields are blank.
    // This runs once on first record load so the fields arrive pre-filled from the Quote.
    _prepopulateFromQuote(rec) {
        const q = rec.Quote;
        const prefill = {};

        if (q) {
            // Direct Quote → Order field mapping
            for (const [orderField, quoteField] of Object.entries(QUOTE_TO_ORDER_MAP)) {
                if (!rec[orderField] && q[quoteField]) {
                    prefill[orderField] = q[quoteField];
                }
            }

            // Contact: Quote.ContactId → BillToContactId + ShipToContactId
            if (q.ContactId) {
                for (const orderField of QUOTE_CONTACT_FIELDS) {
                    if (!rec[orderField]) prefill[orderField] = q.ContactId;
                }
            }

            // Branch + Region from Quote.Owner (nested relationship)
            if (q.Owner) {
                if (!rec.Branch__c && q.Owner.Branch__c) prefill.Branch__c = q.Owner.Branch__c;
                if (!rec.Region__c && q.Owner.Region__c) prefill.Region__c = q.Owner.Region__c;
            }

            // Other_Payment_Terms__c: pre-fill from Quote when Payment_Terms__c is 'Others' or blank
            if (q.Payment_Terms__c && !rec.Other_Payment_Terms__c) {
                if (!rec.Payment_Terms__c || rec.Payment_Terms__c === 'Others') {
                    prefill.Other_Payment_Terms__c = q.Payment_Terms__c;
                }
            }

            // End User details from Quote → Opportunity → OpportunityContactRole (Primary)
            const contact = q.Opportunity?.PrimaryContact;
            if (contact) {
                const lastName = (contact.LastName || '').trim();
                const fullName = contact.Name || [contact.FirstName, contact.LastName].filter(n => n).join(' ') || '';
                const nameNeedsOverride = (saved) => !saved || saved.trim() === lastName;
                if (nameNeedsOverride(rec.End_User_Name__c)           && fullName)           prefill.End_User_Name__c           = fullName;
                if (!rec.End_User_Department__c      && contact.Department) prefill.End_User_Department__c     = contact.Department;
                if (!rec.End_User_Email__c           && contact.Email)      prefill.End_User_Email__c           = contact.Email;
                if (!rec.End_User_Contact_Number__c  && contact.Phone)      prefill.End_User_Contact_Number__c  = contact.Phone;

                // Documents and Payment Follow-up POC — same primary contact.
                if (nameNeedsOverride(rec.Contact_person_Name__c)        && fullName)               prefill.Contact_person_Name__c        = fullName;
                if (!rec.Contact_person_Designation__c && contact.Designation__c) prefill.Contact_person_Designation__c = contact.Designation__c;
                if (!rec.Contact_person_Department__c  && contact.Department)     prefill.Contact_person_Department__c  = contact.Department;
                if (!rec.Contact_person_Email__c       && contact.Email)          prefill.Contact_person_Email__c       = contact.Email;
                if (!rec.Contact_person_Contact__c     && contact.Phone)          prefill.Contact_person_Contact__c     = contact.Phone;
                if (!rec.Doc_Pay_POC_Contact__c        && contact.Id)             prefill.Doc_Pay_POC_Contact__c        = contact.Id;

                // Record which approval-triggering fields came from pre-population so
                // handleSave can skip them when the user hasn't changed them.
                for (const field of SoTabSetup._APPROVAL_FIELDS) {
                    if (prefill[field] !== undefined) this._contactPreSeeded[field] = prefill[field];
                }
            }
        }

        // Default Order_To__c to IIPL when not set
        if (!rec.Order_To__c) prefill.Order_To__c = DEFAULT_ORDER_TO;

        if (Object.keys(prefill).length) {
            this._changedFields = { ...this._changedFields, ...prefill };
        }
    }

    _prepopulateFromAccount(rec) {
        const acc = rec.Account;
        if (!acc) return;
        const prefill = {};
        // Account.BillingAddress/ShippingAddress are compound fields that don't
        // serialize correctly via Apex JSON. We query individual sub-fields instead
        // (Account.BillingStreet, Account.BillingCity etc.) and read them directly.
        // Only populate Order fields if they are currently blank.

        // Billing address
        if (!rec.BillingStreet     && acc.BillingStreet)     prefill.BillingStreet     = acc.BillingStreet;
        if (!rec.BillingCity       && acc.BillingCity)       prefill.BillingCity       = acc.BillingCity;
        if (!rec.BillingState      && acc.BillingState)      prefill.BillingState      = acc.BillingState;
        if (!rec.BillingPostalCode && acc.BillingPostalCode) prefill.BillingPostalCode = acc.BillingPostalCode;
        if (!rec.BillingCountry    && acc.BillingCountry)    prefill.BillingCountry    = acc.BillingCountry;
        if (!rec.Bill_to_GST__c  && acc.Billing_GST__c  && !GST_PLACEHOLDER_VALUES.has(acc.Billing_GST__c))  prefill.Bill_to_GST__c  = acc.Billing_GST__c;

        // Shipping address
        if (!rec.ShippingStreet     && acc.ShippingStreet)     prefill.ShippingStreet     = acc.ShippingStreet;
        if (!rec.ShippingCity       && acc.ShippingCity)       prefill.ShippingCity       = acc.ShippingCity;
        if (!rec.ShippingState      && acc.ShippingState)      prefill.ShippingState      = acc.ShippingState;
        if (!rec.ShippingPostalCode && acc.ShippingPostalCode) prefill.ShippingPostalCode = acc.ShippingPostalCode;
        if (!rec.ShippingCountry    && acc.ShippingCountry)    prefill.ShippingCountry    = acc.ShippingCountry;
        if (!rec.Ship_to_GST__c && acc.Shipping_GST__c && !GST_PLACEHOLDER_VALUES.has(acc.Shipping_GST__c)) prefill.Ship_to_GST__c = acc.Shipping_GST__c;

        if (Object.keys(prefill).length) {
            this._changedFields = { ...this._changedFields, ...prefill };
        }
    }
    @api approvalState;

    @track _changedFields    = {};
    @track _editingApiName   = null;
    @track _editDraft        = '';

    // ── Margin Calculation modal state ────────────────────────────────────────
    @track _showMarginModal  = false;
    @track _netPriceDrafts   = {};   // itemId → Net_Price__c value
    @track _expenseDrafts    = {};   // apiName → value (Clearance, Duty, Installation)

    // ── @api isReadOnly with setter ───────────────────────────────────────────
    // When the orchestrator flips isReadOnly back to true (Cancel or after Save),
    // automatically reset any pending changes so fields revert to stored values.
    _isReadOnly = false;

    @api
    get isReadOnly() { return this._isReadOnly; }
    set isReadOnly(val) {
        const wasEditing = !this._isReadOnly;
        this._isReadOnly = val;
        if (val && wasEditing) {
            // Cancelled or saved — clear pending state
            this._changedFields  = {};
            this._editingApiName = null;
            this._editDraft      = '';
        }
    }

    // ── liveRecord ────────────────────────────────────────────────────────────
    get liveRecord() {
        return this._soRecord ? { ...this._soRecord, ...this._changedFields } : null;
    }

    // ── Section helpers ───────────────────────────────────────────────────────
    _section(name) {
        return (this.fieldConfig || []).filter(f => f.sectionGroup === name);
    }

    _resolveDotPath(obj, path) {
        if (!obj || !path) return null;
        return path.split('.').reduce((cur, k) => (cur != null ? cur[k] : null), obj);
    }

    // ── Header fields ─────────────────────────────────────────────────────────
    get headerFields() {
        const editing = this._editingApiName;
        const live    = this.liveRecord || {};
        const all     = this._section(HEADER_SECTION);
        const halfLen = Math.ceil(all.length / 2);

        return all.map((f, idx) => {
            const rawVal    = this._resolveDotPath(live, f.fieldApiName);
            const isEditing = !this.isReadOnly && !f.isReadOnly && editing === f.fieldApiName;
            const ftype     = (f.fieldType || 'text').toLowerCase();
            return {
                ...f,
                _colSide:      idx < halfLen ? 'left' : 'right',
                _isEditing:    isEditing,
                _displayValue: rawVal != null && rawVal !== '' ? rawVal : '—',
                _editValue:    isEditing ? this._editDraft : (rawVal ?? ''),
                _options:      (f.options || []).map(v => ({ label: v, value: v })),
                _isDate:       ftype === 'date',
                _isCurrency:   ftype === 'currency',
                _isNumber:     ftype === 'number',
                _isPicklist:   ftype === 'picklist',
                _isCheckbox:   ftype === 'checkbox',
                _isTextarea:   ftype === 'textarea',
                _isText:       !['date','currency','number','picklist','checkbox','textarea'].includes(ftype),
                _inputType:    ftype === 'email' ? 'email' : ftype === 'phone' ? 'tel' : ftype === 'url' ? 'url' : 'text',
                _canEdit:      !f.isReadOnly && !this.isReadOnly
            };
        });
    }

    get headerLeftFields()  { return this.headerFields.filter(f => f._colSide === 'left'); }
    get headerRightFields() { return this.headerFields.filter(f => f._colSide === 'right'); }

    // ── Body fields ───────────────────────────────────────────────────────────

    // True only for System Administrator profile — they can override quote-sourced picklist fields.
    get _isSystemAdmin() {
        return this.approvalState?.currentUserProfile === 'System Administrator';
    }

    get bodyFieldConfig() {
        const live    = this.liveRecord;
        const isAdmin = this._isSystemAdmin;
        return (this.fieldConfig || [])
            .filter(f => {
                if (f.sectionGroup === HEADER_SECTION)    return false;
                if (f.sectionGroup === FINANCIAL_SECTION) return false;
                if (f.fieldApiName === 'Exchange_Rate__c' && (live?.CurrencyIsoCode || 'INR') === 'INR') return false;
                return true;
            })
            .map(f => {
                // Force read-only on quote-sourced picklist fields for non-admins
                if (!isAdmin && QUOTE_LOCKED_FIELDS.has(f.fieldApiName)) {
                    return { ...f, isReadOnly: true };
                }
                return f;
            });
    }

    // ── Financial summary ─────────────────────────────────────────────────────
    get financialFields() {
        const live   = this.liveRecord || {};
        const sym    = CURRENCY_SYMBOLS[live.CurrencyIsoCode || 'INR'] || '';
        const fields = this._section(FINANCIAL_SECTION);
        return fields.map((f, idx) => {
            const isLast   = idx === fields.length - 1;
            const cellBase = `flex:1;padding:12px 16px;text-align:center;border-right:${isLast ? 'none' : '1px solid #dddbda'};`;
            return {
                ...f,
                _displayValue: fmtNum(live[f.fieldApiName]),
                _symbol:       sym,
                _cellStyle:    isLast ? cellBase + 'background:#f0f8ff;' : cellBase,
                _valueStyle:   isLast ? 'font-size:17px;font-weight:700;color:#0176d3;' : 'font-size:15px;font-weight:600;'
            };
        });
    }

    get hasSummaryFields()   { return this.financialFields.length > 0; }
    get isExchangeRateFrozen() { return !!(this.liveRecord?.Setup_Frozen__c); }

    // ── Documents and Payment Follow-up POC ───────────────────────────────────
    get pocFields() {
        const live = this.liveRecord || {};
        return [
            { key: 'poc_name',        field: 'Contact_person_Name__c',        label: 'Name',           inputType: 'text'  },
            { key: 'poc_designation', field: 'Contact_person_Designation__c', label: 'Designation',    inputType: 'text'  },
            { key: 'poc_dept',        field: 'Contact_person_Department__c',  label: 'Department',     inputType: 'text'  },
            { key: 'poc_email',       field: 'Contact_person_Email__c',       label: 'Email',          inputType: 'email' },
            { key: 'poc_phone',       field: 'Contact_person_Contact__c',     label: 'Contact Number', inputType: 'tel'   }
        ].map(f => {
            const val = live[f.field] != null ? live[f.field] : '';
            return { ...f, value: val, displayValue: val || '—' };
        });
    }

    handlePocFieldChange(event) {
        const field = event.currentTarget.dataset.field;
        const value = event.detail.value;
        if (field) {
            this._changedFields = { ...this._changedFields, [field]: value };
        }
    }

    // ── Inline edit handlers (header cells) ───────────────────────────────────
    handleEditOpen(event) {
        if (this.isReadOnly) return;
        const apiName = event.detail?.apiName;
        const field   = this._section(HEADER_SECTION).find(f => f.fieldApiName === apiName);
        if (!field || field.isReadOnly) return;
        this._editingApiName = apiName;
        this._editDraft      = this._resolveDotPath(this.liveRecord, apiName) ?? '';
    }

    handleEditChange(event) { this._editDraft = event.detail?.value ?? ''; }

    handleEditSave(event) {
        const apiName = event.detail?.apiName;
        const field   = this._section(HEADER_SECTION).find(f => f.fieldApiName === apiName);
        // Mandatory check: block save and signal error to the parent so it can be surfaced
        if (field?.isMandatory && (this._editDraft === '' || this._editDraft === null || this._editDraft === undefined)) {
            this.dispatchEvent(new CustomEvent('taberror', {
                detail: { message: `${field.label || apiName} is required.` },
                bubbles: true, composed: true
            }));
            return;
        }
        this._changedFields  = { ...this._changedFields, [apiName]: this._editDraft };
        this._editingApiName = null;
    }

    handleEditCancel() {
        this._editingApiName = null;
        this._editDraft      = '';
    }

    // ── Body field changes ────────────────────────────────────────────────────
    handleFieldChange(event) {
        const { apiName, value } = event.detail || {};
        if (apiName) {
            this._changedFields = { ...this._changedFields, [apiName]: value };

            // When user switches Payment_Terms__c to 'Others', auto-fill Other_Payment_Terms__c
            // from the linked Quote (if the field is currently blank).
            if (apiName === 'Payment_Terms__c' && value === 'Others') {
                const quoteTerms = this._soRecord?.Quote?.Payment_Terms__c;
                const live = this.liveRecord || {};
                if (quoteTerms && !live.Other_Payment_Terms__c) {
                    this._changedFields = { ...this._changedFields, Other_Payment_Terms__c: quoteTerms };
                }
            }

            // Recompute derived cost fields whenever a relevant input changes
            this._computeCosts();
        }
    }

    // ── Auto-calculate cost fields ────────────────────────────────────────────
    // Formulas ported exactly from the old orderCheckListCmp.handleSubTotalChange()
    // and handlePbgCostChange(). All cost fields are plain currency fields in the
    // org — the calculation lives in JS and is saved with the rest of the form.
    //
    // Additional Warranty and AMC are DISABLED for FC type orders (old component
    // used showpoTermsOptionsForFC = true to disable them) — handled via CMT
    // visibility condition on S_AddlWarranty and S_AMC: Type_of_Order__c != FC.

    _computeCosts() {
        const live   = this.liveRecord || {};
        const toNum  = (v) => parseFloat(v) || 0;
        const subTotal = toNum(live.TotalPrice__c); // SubTotal__c in old component = TotalPrice__c
        const computed = {};

        // ── Installation Cost ─────────────────────────────────────────────────
        // Old formula: max(subTotal × 0.5%, 3000)
        if (subTotal > 0) {
            const calc = (subTotal * 0.5) / 100;
            computed.Installation_costs__c = calc >= 3000 ? calc : 3000;
        } 

        // ── Warranty Cost ─────────────────────────────────────────────────────
        // Old formula: max(subTotal × 2.5%, 25000) × duration
        // Only when Additional_Warranty = Yes and duration is set
        const warrantyDuration = parseInt(live.Additional_Warranty_Duration__c, 10) || 0;
        if (live.Additional_Warranty__c === 'Yes' && warrantyDuration > 0 && subTotal > 0) {
            const ratePerYear = Math.max((subTotal * 25) / 1000, 25000);
            computed.Warranty_Cost__c = ratePerYear * warrantyDuration;
        } else {
            computed.Warranty_Cost__c = 0;
        }

        // ── AMC Cost ─────────────────────────────────────────────────────────
        // Old formula: max(subTotal × 2.5%, 20000) × duration
        const amcDuration = parseInt(live.AMC_Duration__c, 10) || 0;
        if (live.AMC_offered_to_the_customer__c === 'Yes' && amcDuration > 0 && subTotal > 0) {
            const ratePerYear = Math.max((subTotal * 25) / 1000, 20000);
            computed.AMC_Cost__c = ratePerYear * amcDuration;
        } else {
            computed.AMC_Cost__c = 0;
        }

        // ── Cost of PBG ──────────────────────────────────────────────────────
        // Old formula: (Value_of_PBG × Period × 36) / 1000
        const pbgValue  = toNum(live.Value_of_PBG__c);
        const pbgPeriod = toNum(live.Period_of_PBG__c);
        if (live.PBG__c === 'Yes' && pbgValue > 0 && pbgPeriod > 0) {
            computed.Cost_of_PBG__c = (pbgValue * pbgPeriod * 36) / 1000;
        } else {
            computed.Cost_of_PBG__c = 0;
        }

        // ── Overall Expenses ──────────────────────────────────────────────────
        // Old formula (handleOverAllExpensesChange): sum of all components
        // Note: old code also included subTotal1 (FOC), IQ/OQ cost, commission —
        // those live in other tabs (Finance/Approvals) and are not available here.
        // Overall_Expenses__c on Setup tab covers the Setup-tab components only;
        // the full rollup happens in the Finance/Approvals tab.
        const installation = toNum(computed.Installation_costs__c ?? live.Installation_costs__c);
        const warrantyCost = (live.Additional_Warranty__c === 'Yes') ? toNum(computed.Warranty_Cost__c) : 0;
        const amcCost      = (live.AMC_offered_to_the_customer__c === 'Yes') ? toNum(computed.AMC_Cost__c) : 0;
        const pbgCost      = (live.PBG__c === 'Yes') ? toNum(computed.Cost_of_PBG__c) : 0;
        const transport    = toNum(live.Transporation_Charges__c);

        computed.Overall_Expenses__c = installation + warrantyCost + amcCost + pbgCost + transport;

        // Merge into _changedFields so they're included in the save payload
        this._changedFields = { ...this._changedFields, ...computed };
    }

    // ── Margin Calculation modal ──────────────────────────────────────────────

    get hasMarginPermission() { return hasMarginCalcPermission === true; }
    get showMarginModal()     { return this._showMarginModal; }

    handleOpenMarginModal()  { this._showMarginModal = true; }
    handleCloseMarginModal() {
        this._showMarginModal = false;
        this._netPriceDrafts  = {};
        this._expenseDrafts   = {};
    }

    // Line items enriched with Net Price for table display
    get marginRows() {
        const sym = CURRENCY_SYMBOLS[(this.liveRecord || {}).CurrencyIsoCode || 'INR'] || '₹';
        return (Array.isArray(this.orderItems) ? this.orderItems : []).map((item, idx) => {
            const netVal = this._netPriceDrafts[item.Id] !== undefined
                ? this._netPriceDrafts[item.Id]
                : toNum(item.Net_Price__c);
            return {
                key:           item.Id || String(idx),
                rowNum:        idx + 1,
                productName:   item.Product_Name__c || item.Description || '—',
                qty:           item.Quantity != null ? item.Quantity : '—',
                totalPriceFmt: fmtCur(item.Total_Price__c, sym),
                netPrice:      netVal,
                id:            item.Id
            };
        });
    }
    get hasMarginRows() { return this.marginRows.length > 0; }

    // Quote add-on rows (currency values, read-only) + calculated FOC
    get addonRows() {
        const q   = (this._soRecord || {}).Quote || {};
        const sym = CURRENCY_SYMBOLS[(this.liveRecord || {}).CurrencyIsoCode || 'INR'] || '₹';
        
        // Map Quote add-on fields
        const quoteAddons = ADDON_VALUES.map(a => ({
            key:      a.quoteField,
            label:    a.label,
            valueFmt: fmtCur(q[a.quoteField], sym),
            isSubtraction: false
        }));
        
        // Calculate FOC total from child records
        const totalFocValue = (Array.isArray(this.focItems) ? this.focItems : []).reduce((sum, item) => {
            const value = parseFloat(item?.Value__c);
            return sum + (Number.isNaN(value) ? 0 : value);
        }, 0);
        
        // Add FOC as the last row with negative formatting
        quoteAddons.push({
            key:      'FOC_CALCULATED',
            label:    'FOC Value',
            valueFmt: totalFocValue > 0 ? '− ' + fmtCur(totalFocValue, sym) : fmtCur(0, sym),
            isSubtraction: true
        });
        
        return quoteAddons;
    }

    // Expense field helpers (draft-aware)
    _expVal(apiName) {
        return this._expenseDrafts[apiName] !== undefined
            ? this._expenseDrafts[apiName]
            : toNum((this._soRecord || {})[apiName]);
    }
    get clearanceVal()    { return this._expVal('Clearance_Charges__c'); }
    get customDutyVal()   { return this._expVal('Customs_Duty_Charges__c'); }
    get installationVal() { return this._expVal('Installation_costs__c'); }

    // Totals
    get totalSalePrice() {
        return (this.orderItems || []).reduce((s, i) => s + toNum(i.Total_Price__c), 0);
    }
    get totalNetPrice() {
        return (this.orderItems || []).reduce((s, i) => {
            const d = this._netPriceDrafts[i.Id];
            return s + (d !== undefined ? toNum(d) : toNum(i.Net_Price__c));
        }, 0);
    }
    get grossProfit() { return this.totalSalePrice - this.totalNetPrice; }

    get totalAddonsCost() {
        const q = (this._soRecord || {}).Quote || {};
        
        // Sum all Quote add-on fields (excluding FOC which is calculated separately)
        const quoteAddonsTotal = ADDON_VALUES.reduce((s, a) => s + toNum(q[a.quoteField]), 0);
        
        // Calculate FOC total from child records
        const totalFocValue = (Array.isArray(this.focItems) ? this.focItems : []).reduce((sum, item) => {
            const value = parseFloat(item?.Value__c);
            return sum + (Number.isNaN(value) ? 0 : value);
        }, 0);
        
        // Subtract FOC from the total (FOC reduces the add-on cost)
        return quoteAddonsTotal + totalFocValue;
    }
    get totalExpenses() {
        return this.totalAddonsCost + this.clearanceVal + this.customDutyVal + this.installationVal;
    }
    get netProfit() { return this.grossProfit - this.totalExpenses; }
    get netProfitPct() {
        const s = this.totalSalePrice;
        return s > 0 ? (this.netProfit / s) * 100 : 0;
    }

    // Formatted display for modal summary
    get _sym() { return CURRENCY_SYMBOLS[(this.liveRecord || {}).CurrencyIsoCode || 'INR'] || '₹'; }
    get totalSalePriceFmt()  { return fmtCur(this.totalSalePrice, this._sym); }
    get totalNetPriceFmt()   { return fmtCur(this.totalNetPrice, this._sym); }
    get grossProfitFmt()     { return fmtCur(this.grossProfit, this._sym); }
    get totalAddonsFmt()     { return fmtCur(this.totalAddonsCost, this._sym); }
    get totalExpensesFmt()   { return fmtCur(this.totalExpenses, this._sym); }
    get netProfitFmt()       { return fmtCur(this.netProfit, this._sym); }
    get netProfitPctFmt()    { return this.netProfitPct.toFixed(2) + '%'; }
    get grossProfitStyle()   { return this.grossProfit < 0 ? 'font-weight:700;color:#c23934;' : 'font-weight:700;color:#027e46;'; }
    get netProfitStyle()     { return this.netProfit < 0 ? 'font-size:18px;font-weight:700;color:#c23934;' : 'font-size:18px;font-weight:700;color:#027e46;'; }
    get netProfitPctStyle()  { return this.netProfitPct < 0 ? 'font-size:14px;font-weight:700;color:#c23934;' : 'font-size:14px;font-weight:700;color:#027e46;'; }

    // Margin modal field change handlers
    handleNetPriceChange(event) {
        const itemId = event.currentTarget.dataset.id;
        const val    = parseFloat(event.detail.value) || 0;
        if (itemId) this._netPriceDrafts = { ...this._netPriceDrafts, [itemId]: val };
    }
    handleExpenseChange(event) {
        const apiName = event.currentTarget.dataset.field;
        const val     = parseFloat(event.detail.value) || 0;
        if (apiName) this._expenseDrafts = { ...this._expenseDrafts, [apiName]: val };
    }

    // Margin modal Save — fires its own tabsave independent of the form's Save
    handleMarginSave() {
        const fieldMap = {
            Clearance_Charges__c:   this.clearanceVal,
            Customs_Duty_Charges__c: this.customDutyVal,
            Installation_costs__c:  this.installationVal,
            Gross_Profit__c:        this.grossProfit,
            Net_Profit__c:          this.netProfit,
            Net_Profit_Pct__c:      this.netProfitPct
        };
        const itemList = Object.entries(this._netPriceDrafts).map(([id, netPrice]) => ({
            Id: id, Net_Price__c: netPrice
        }));
        this.dispatchEvent(new CustomEvent('tabsave', {
            detail: { fieldMap, itemList, _refreshOnly: false },
            bubbles: true, composed: true
        }));
        this.handleCloseMarginModal();
    }

    // ── Save: validate all mandatory fields then fire tabsave ───────────────────
    @api
    handleSave() {
        // 1. Validate body fields (soTabGeneric handles its own lightning-input required attributes)
        const gen      = this.template.querySelector('c-so-tab-generic');
        const bodyOk   = gen ? gen.reportValidity() : true;

        // 1b. Validate max values for duration fields
        const liveRec = this.liveRecord || {};
        const durationErrors = [];
        if (liveRec.Additional_Warranty_Duration__c && parseFloat(liveRec.Additional_Warranty_Duration__c) > 15) {
            durationErrors.push('Additional Warranty Duration cannot exceed 15 years');
        }
        if (liveRec.AMC_Duration__c && parseFloat(liveRec.AMC_Duration__c) > 15) {
            durationErrors.push('AMC Duration cannot exceed 15 years');
        }
        if (durationErrors.length) {
            this.dispatchEvent(new CustomEvent('taberror', {
                detail: { message: durationErrors.join(' · ') },
                bubbles: true, composed: true
            }));
            return;
        }

        // 2. Validate header mandatory fields against the live record
        const live     = this.liveRecord || {};
        const missing  = this._section(HEADER_SECTION)
            .filter(f => f.isMandatory && !f.isReadOnly)
            .filter(f => {
                const v = this._resolveDotPath(live, f.fieldApiName);
                return v === null || v === undefined || v === '' || v === false;
            });

        if (!bodyOk || missing.length) {
            // Surface the first missing header field as a toast via taberror
            if (missing.length) {
                this.dispatchEvent(new CustomEvent('taberror', {
                    detail: { message: missing.map(f => `${f.label || f.fieldApiName} is required`).join(' · ') },
                    bubbles: true, composed: true
                }));
            }
            return;
        }

        // If Payment_Terms__c is not 'Others', clear Other_Payment_Terms__c so CAD (or other)
        // saves don't carry over stale free-text payment terms from a previous 'Others' selection.
        if (live.Payment_Terms__c && live.Payment_Terms__c !== 'Others') {
            this._changedFields = { ...this._changedFields, Other_Payment_Terms__c: null };
        }

        // Save POC fields back to the linked Contact record (if any)
        const pocContactId = live.Doc_Pay_POC_Contact__c;
        if (pocContactId) {
            const pocMap = {};
            const nameFull = live.Contact_person_Name__c || '';
            if (nameFull) {
                const spaceIdx = nameFull.indexOf(' ');
                if (spaceIdx > 0) {
                    pocMap.FirstName = nameFull.substring(0, spaceIdx);
                    pocMap.LastName  = nameFull.substring(spaceIdx + 1);
                } else {
                    pocMap.LastName = nameFull;
                }
            }
            if (live.Contact_person_Designation__c != null) pocMap.Designation__c = live.Contact_person_Designation__c;
            if (live.Contact_person_Department__c  != null) pocMap.Department     = live.Contact_person_Department__c;
            if (live.Contact_person_Email__c       != null) pocMap.Email          = live.Contact_person_Email__c;
            if (live.Contact_person_Contact__c     != null) pocMap.Phone          = live.Contact_person_Contact__c;
            if (Object.keys(pocMap).length > 0) {
                savePOCContactFields({ contactId: pocContactId, fieldMapJson: JSON.stringify(pocMap) })
                    .catch(e => console.error('POC Contact save failed:', e));
            }
        }

        // Build save payload — exclude any approval-triggering field whose value is still
        // the pre-seeded contact value (user hasn't changed it) to avoid firing the
        // End User Details Approval flow on pre-population saves.
        const saveFields = { ...this._changedFields };
        for (const [field, preSeeded] of Object.entries(this._contactPreSeeded)) {
            if (saveFields[field] === preSeeded) delete saveFields[field];
        }
        this.dispatchEvent(new CustomEvent('tabsave', {
            detail: { fieldMap: saveFields },
            bubbles: true, composed: true
        }));
        // _changedFields reset by orchestrator via isReadOnly setter after save
    }
}