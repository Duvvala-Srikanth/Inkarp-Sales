import { LightningElement, api, wire } from 'lwc';
import { NavigationMixin, CurrentPageReference } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { getObjectInfo } from 'lightning/uiObjectInfoApi';
import { getLayout }     from 'lightning/uiLayoutApi';
import { getRecord } from 'lightning/uiRecordApi';
import saveSelections    from '@salesforce/apex/LeadVendorLookupController.saveSelections';
import getStdCodeByCityName from '@salesforce/apex/StdCodeMappingUtil.getStdCodeByCityName';
import validateLeadDuplicate from '@salesforce/apex/LeadDuplicateCheckerController.validateLeadDuplicate';
import getPrefill from '@salesforce/apex/LeadPrefillController.getPrefill';
import getRelatedContacts from '@salesforce/apex/LeadPrefillController.getRelatedContacts';

const LEAD_OBJECT = { objectApiName: 'Lead' };
const INDIA_COUNTRY_CODE = '91';
 
const EXCLUDED_FIELDS = new Set([
    'OwnerId',
    'CreatedById',
    'CreatedDate',
    'LastModifiedById',
    'LastModifiedDate',
    // Exclude GST and Unregistered fields from the auto-rendered layout
    // so they can be rendered together in a custom block with bespoke validation.
    'GST_No__c',
    'UnRegistered_Business__c'
]);

export default class LeadRecordForm extends NavigationMixin(LightningElement) {
 
    // Fields we want to visually mark as required in the template (always required)
    REQUIRED_FIELDS = new Set([
        'Email',
        'Place_of_Supply__c',
        'MobilePhone',
        'Mobile',
        // Add likely custom field API names for vendor/products if present
        'Products_of_Interest__c',
        'Vendor_Principal__c'
    ]);

    /** Passed from Aura leadActionOverride — null for New */
    @api recordId;

    // Tracks whether the Lead is unregistered (checkbox). Defaults to false (registered).
    isUnregistered = false;

    /** Passed from Aura leadActionOverride — always 'Lead' */
    @api objectApiName = 'Lead';

    // ── Internal ────────────────────────────────────────────────────────

    _mode        = 'view';
    _contextRtId = null;
    _defaultRtId = null;
    _layoutMode  = 'Create';

    pendingSelections = [];
    sections          = [];
    layoutError       = false;
    hasSelectionChanges = false;
    isSaving = false;
    isProgrammaticSubmit = false;
    showDuplicateModal = false;
    duplicateRecordId = null;
    duplicateRecordName = '';
    duplicateObjectApiName = 'Lead';
    duplicateMessage = '';
    pendingSubmitFields = null;

    // ── Account / Contact selection step (New mode only) ────────────────
    // For brand-new leads we first ask the user to (optionally) pick an
    // existing Account and a related Contact, then prefill the form.
    selectionCompleted = false;
    selectedAccountId  = null;
    selectedContactId  = null;
    relatedContactOptions = [];
    contactSearchTerm  = '';
    contactsLoading    = false;
    contactDropdownOpen = false;
    selectedContactLabel = '';
    prefillLoading     = false;
    // Map of Lead field API name -> value, applied to lightning-input-fields.
    prefill = {};

    // Show extra fields in the Account picker results so users can disambiguate
    // companies with similar names (city + GST).
    accountDisplayInfo = {
        additionalFields: ['BillingCity', 'Billing_GST__c']
    };
    accountMatchingInfo = {
        primaryField: { fieldPath: 'Name' }
    };

    // Contact picker shows email alongside the name.
    contactDisplayInfo = {
        additionalFields: ['Email']
    };
    contactMatchingInfo = {
        primaryField: { fieldPath: 'Name' }
    };

    get showSelectionScreen() {
        return this._mode === 'new' && !this.selectionCompleted;
    }

    get showFormStep() {
        return !this.showSelectionScreen && !this.isViewMode;
    }

    get contactPickerDisabled() {
        return this.prefillLoading || !this.selectedAccountId;
    }

    // Filter the Contact picker to the chosen Account once one is selected.
    get contactPickerFilter() {
        if (!this.selectedAccountId) return undefined;
        return {
            criteria: [
                {
                    fieldPath: 'AccountId',
                    operator: 'eq',
                    value: this.selectedAccountId
                }
            ]
        };
    }

    async handleAccountSelect(event) {
        const recId = event?.detail?.recordId || null;
        this.selectedAccountId = recId;
        // Clear any previously chosen contact when the account changes.
        this.selectedContactId = null;
        this.selectedContactLabel = '';
        this.contactSearchTerm = '';
        this.contactDropdownOpen = false;
        this.relatedContactOptions = [];

        if (!recId) return;
        this.contactsLoading = true;
        try {
            const rows = await getRelatedContacts({ accountId: recId });
            this.relatedContactOptions = Array.isArray(rows) ? rows : [];
        } catch (e) {
            this._toast('Warning', 'Could not load contacts: ' + this._errMsg(e), 'warning');
            this.relatedContactOptions = [];
        } finally {
            this.contactsLoading = false;
        }
    }

    get hasRelatedContacts() {
        return this.relatedContactOptions && this.relatedContactOptions.length > 0;
    }

    get filteredContactOptions() {
        const term = (this.contactSearchTerm || '').trim().toLowerCase();
        const list = !term
            ? this.relatedContactOptions
            : this.relatedContactOptions.filter(o => {
                const hay = `${o.label || ''} ${o.description || ''}`.toLowerCase();
                return hay.includes(term);
            });
        // Compute per-row CSS class for selection highlight.
        return list.map(o => ({
            ...o,
            listItemClass:
                'slds-listbox__item' +
                (o.value === this.selectedContactId ? ' slds-is-selected' : '')
        }));
    }

    get contactInputDisplayValue() {
        // While dropdown is open the user is searching; show their query.
        // Otherwise show the chosen contact's name.
        return this.contactDropdownOpen
            ? this.contactSearchTerm
            : (this.selectedContactLabel || this.contactSearchTerm);
    }

    get contactDropdownClass() {
        const base =
            'slds-combobox slds-dropdown-trigger slds-dropdown-trigger_click';
        return this.contactDropdownOpen ? base + ' slds-is-open' : base;
    }

    get contactNoResults() {
        return (
            this.contactDropdownOpen &&
            !this.contactsLoading &&
            this.filteredContactOptions.length === 0
        );
    }

    handleContactFocus() {
        if (!this.selectedAccountId) return;
        this.contactDropdownOpen = true;
    }

    handleContactInput(event) {
        this.contactSearchTerm = event?.target?.value || '';
        this.contactDropdownOpen = true;
        // Typing implicitly clears the prior selection.
        if (this.selectedContactId) {
            this.selectedContactId = null;
            this.selectedContactLabel = '';
        }
    }

    handleContactBlur() {
        // Delay so a mousedown on an option can register before the dropdown closes.
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        setTimeout(() => {
            this.contactDropdownOpen = false;
            // If the user typed but never picked anything, restore the previous label.
            if (!this.selectedContactId) {
                this.contactSearchTerm = '';
            } else {
                this.contactSearchTerm = this.selectedContactLabel;
            }
        }, 150);
    }

    handleContactOptionPick(event) {
        const id = event.currentTarget.dataset.id;
        const option = this.relatedContactOptions.find(o => o.value === id);
        if (!option) return;
        this.selectedContactId = id;
        this.selectedContactLabel = option.label || '';
        this.contactSearchTerm = option.label || '';
        this.contactDropdownOpen = false;
    }

    handleContactClear() {
        this.selectedContactId = null;
        this.selectedContactLabel = '';
        this.contactSearchTerm = '';
        this.contactDropdownOpen = false;
    }

    get noContactsMessage() {
        if (!this.selectedAccountId) return 'Pick an Account first.';
        if (this.contactsLoading) return '';
        if (!this.hasRelatedContacts) return 'No related contacts found for this account.';
        return '';
    }

    async handleSelectionContinue() {
        if (this.selectedAccountId || this.selectedContactId) {
            this.prefillLoading = true;
            try {
                const values = await getPrefill({
                    accountId: this.selectedAccountId,
                    contactId: this.selectedContactId
                });
               
                this.prefill = values ? { ...values } : {};

                // Sync state that drives conditional UI / required logic.
                if (typeof this.prefill.UnRegistered_Business__c !== 'undefined') {
                    this.isUnregistered =
                        this.prefill.UnRegistered_Business__c === true ||
                        this.prefill.UnRegistered_Business__c === 'true';
                }
                if (this.prefill.Place_of_Supply__c) {
                    this.placeOfSupplyValue = this.prefill.Place_of_Supply__c;
                }
            } catch (e) {
                this._toastSticky(
                    'Warning',
                    'Could not load prefill values: ' + this._errMsg(e),
                    'warning'
                );
            } finally {
                this.prefillLoading = false;
            }
        }
        this.selectionCompleted = true;
        this._rebuildSections();
    }

    get showBackButton() {
        return this._mode === 'new';
    }

    handleBackToSelection() {
        this.selectionCompleted = false;
    }

    handleSelectionSkip() {
        this.prefill = {};
        this.selectionCompleted = true;
    }

    // Vendor UI state for minimal validation feedback
    vendorError = '';
    
    // Track current Status for dynamic required field marking
    currentStatus = '';

    // Track Place of Supply value to conditionally show the manual "Not Listed" city input
    placeOfSupplyValue = '';
    notListedCity = '';

    get showNotListedInput() {
        return this.placeOfSupplyValue === 'Not Listed';
    }

    handleNotListedCityChange(event) {
        this.notListedCity = event?.detail?.value || event?.target?.value || '';
    }

    // Computed property for vendor required state
    get vendorRequired() {
        // Vendor NOT required for new records OR when editing with Status != "Contacted"
        const isNewRecord = !this.recordId;
        return !isNewRecord && this.currentStatus === 'Contacted';
    }

    // ── Wires ───────────────────────────────────────────────────────────
 
    @wire(getObjectInfo, { objectApiName: LEAD_OBJECT })
    wiredObjectInfo({ data }) {
        if (data) this._defaultRtId = data.defaultRecordTypeId || null;
    }

    // When editing an existing Lead, fetch the UnRegistered_Business__c and Status values so
    // the UI can mark GST and status-dependent fields as required/not required appropriately on load.
    currentRelatedVendorsValue = null;

    @wire(getRecord, { recordId: '$recordId', fields: ['Lead.UnRegistered_Business__c', 'Lead.Status', 'Lead.Related_Vendors__c', 'Lead.Place_of_Supply__c', 'Lead.City'] })
    wiredLeadRecord({ data }) {
        if (data && data.fields) {
            // Handle UnRegistered_Business__c
            if (typeof data.fields.UnRegistered_Business__c !== 'undefined') {
                this.isUnregistered = !!data.fields.UnRegistered_Business__c.value;
            } else {
                // For new records recordId is undefined — treat as registered by default (GST required)
                this.isUnregistered = false;
            }
            
            // Handle Status for dynamic required field marking
            if (typeof data.fields.Status !== 'undefined') {
                const newStatus = data.fields.Status.value || '';
                if (this.currentStatus !== newStatus) {
                    this.currentStatus = newStatus;
                    // Trigger section rebuild if layout data is already loaded
                    this._rebuildSections();
                }
            }

            if (typeof data.fields.Related_Vendors__c !== 'undefined') {
                this.currentRelatedVendorsValue = data.fields.Related_Vendors__c.value || null;
            }

            // Initialize Place of Supply state so the manual city input renders on edit
            if (typeof data.fields.Place_of_Supply__c !== 'undefined') {
                const nextPos = data.fields.Place_of_Supply__c.value || '';
                if (this.placeOfSupplyValue !== nextPos) {
                    this.placeOfSupplyValue = nextPos;
                    this._rebuildSections();
                }
                if (this.placeOfSupplyValue === 'Not Listed' && typeof data.fields.City !== 'undefined') {
                    this.notListedCity = data.fields.City.value || '';
                }
            }
        } else {
            // For new records
            this.isUnregistered = false;
            this.currentStatus = '';
            this.currentRelatedVendorsValue = null;
        }
    }

    @wire(CurrentPageReference)
    wiredPageRef(pageRef) {
        if (!pageRef) return;
        const attrs = pageRef.attributes || {};
        const state = pageRef.state      || {};

        const action = attrs.actionName || '';
        if (action === 'new' || (!attrs.recordId && !this.recordId)) {
            this._mode       = 'new';
            this._layoutMode = 'Create';
        } else if (action === 'edit') {
            this._mode       = 'edit';
            this._layoutMode = 'Edit';
        } else {
            this._mode       = 'view';
            this._layoutMode = 'Edit';
        }

        this._contextRtId = state.recordTypeId || this._decodeRtId(state.inContextOfRef);
    }

    // Store the layout data for rebuilding sections when Status changes
    _layoutData = null;

    @wire(getLayout, {
        objectApiName : '$objectApiName',
        layoutType    : 'Full',
        mode          : '$_layoutMode',
        recordTypeId  : '$effectiveRecordTypeId'
    })
    wiredLayout({ data, error }) {
        if (data) {
            this.layoutError = false;
            this._layoutData = data;
            this.sections    = this._buildSections(data);
        } else if (error) {
            this.layoutError = true;
            this._layoutData = null;
            this.sections    = [];
            console.error('[leadRecordForm] getLayout error', error);
        }
    }

    /**
     * Rebuild sections with current Status-dependent required state
     */
    _rebuildSections() {
        if (this._layoutData) {
            this.sections = this._buildSections(this._layoutData);
        }
    }

    // ── Computed ────────────────────────────────────────────────────────

    get isViewMode() {
        return this._mode === 'view';
    }

    get cardTitle() {
        return this._mode === 'new'  ? 'New Lead'
             : this._mode === 'edit' ? 'Edit Lead'
             : 'Lead';
    }

    get hasSections() {
        return this.sections.length > 0;
    }

    get effectiveRecordTypeId() {
        return this._contextRtId || this._defaultRtId || undefined;
    }

    get duplicateRecordLabel() {
        return this.duplicateObjectApiName === 'Opportunity' ? 'Opportunity' : 'Lead';
    }

    get duplicateModalTitle() {
        return this.isOpportunityDuplicate
            ? 'Duplicate Opportunity Found'
            : 'Duplicate Lead Found';
    }

    get duplicateRecordCardLabel() {
        return `Existing ${this.duplicateRecordLabel}`;
    }

    get isOpportunityDuplicate() {
        return this.duplicateObjectApiName === 'Opportunity';
    }

    get duplicatePromptMessage() {
        return this.isOpportunityDuplicate
            ? 'A duplicate Opportunity was found. Do you still want to create?'
            : this.duplicateMessage;
    }

    get showDuplicateCreateAction() {
        return this.isOpportunityDuplicate;
    }

    get duplicateRecordUrl() {
        return this.duplicateRecordId && this.duplicateObjectApiName
            ? `/lightning/r/${this.duplicateObjectApiName}/${this.duplicateRecordId}/view`
            : '#';
    }

    get hasDuplicateRecordLink() {
        return !!this.duplicateRecordId && !!this.duplicateObjectApiName;
    }

    // ── Handlers ────────────────────────────────────────────────────────
 
    handleSelectionsChange(event) {
        const payload = event?.detail;
        // JSON round-trip strips LWC CustomEvent Proxy wrappers immediately on receipt
        this.pendingSelections = Array.isArray(payload)
            ? JSON.parse(JSON.stringify(payload))
            : [];
        this.hasSelectionChanges = true;

        // Clear vendor error state when user selects vendors
        if (Array.isArray(this.pendingSelections) && this.pendingSelections.length > 0) {
            this.vendorError = '';
        }
    }

    /**
     * Handle change on the UnRegistered_Business__c input so we can toggle GST
     * required state in real time.
     */
    handleUnregisteredChange(event) {
        // For checkbox lightning-input-field, event.target.checked is the reliable property.
        // Some implementations emit event.detail.value for other input types; handle both.
        const target = event?.target;
        let val = undefined;
        if (target && typeof target.checked !== 'undefined') val = target.checked;
        else if (event?.detail && typeof event.detail.value !== 'undefined') val = event.detail.value;
        // Normalize to boolean
        this.isUnregistered = (val === true || val === 'true');
    }

    /**
     * Handle change on any field, specifically tracking Status field changes
     * to dynamically mark fields as required when Status becomes "Contacted"
     */
    handleFieldChange(event) {
        const fieldName = event?.target?.fieldName;
        
        // Track Place of Supply changes to toggle the manual "Not Listed" city input
        // and hide/show the Address > City row accordingly.
        if (fieldName === 'Place_of_Supply__c') {
            const newVal = event?.detail?.value || event?.target?.value || '';
            if (this.placeOfSupplyValue !== newVal) {
                this.placeOfSupplyValue = newVal;
                if (newVal !== 'Not Listed') {
                    this.notListedCity = '';
                }
                this._rebuildSections();
            }
        }

        // If Status field changes, update currentStatus and rebuild sections
        if (fieldName === 'Status') {
            const newStatus = event?.detail?.value || event?.target?.value || '';
            if (this.currentStatus !== newStatus) {
                this.currentStatus = newStatus;
                // Rebuild sections to update required field markers
                this._rebuildSections();
            }
        }
    }

    /**
     * Check if a field should be marked as required based on:
     * 1. Base required fields (always required)
     * 2. Status-dependent fields (required when Status = "Contacted" or "On Hold")
     */
    _isFieldRequired(apiName) {
        // Base required fields
        if (this.REQUIRED_FIELDS.has(apiName)) return true;

        // Status = "Contacted" required fields
        if (this.currentStatus === 'Contacted') {
            const contactedFields = ['Industry', 'Customer_Type__c', 'Street', 'Address'];
            if (contactedFields.includes(apiName)) return true;
        }

        // Status = "On Hold" required fields
        if (this.currentStatus === 'On Hold') {
            const onHoldFields = ['Hold_Reason__c', 'Follow_Up_Date__c'];
            if (onHoldFields.includes(apiName)) return true;
        }

        // Status = "New" required fields (also applies to brand-new records before status is set)
        if (this.currentStatus === 'New' || (!this.recordId && !this.currentStatus)) {
            const newStageFields = ['Department__c', 'Job_Title__c', 'Purchase_Plan__c'];
            if (newStageFields.includes(apiName)) return true;
        }

        return false;
    }

    get isGstRequired() {
        // GST is required when UnRegistered_Business__c is NOT checked
        return !this.isUnregistered;
    }

    /**
     * handleSubmit
     *
     * We intentionally re-introduce a lightweight onsubmit handler that performs
     * client-side validation and only calls event.preventDefault() when the data
     * is invalid. This avoids the previous programmatic submit pattern (which
     * caused onsuccess to be skipped) — we do not perform programmatic .submit()
     * here, we simply block the native submit when validations fail.
     *
     * Validation rules enforced client-side:
     *  - Place_of_Supply__c is required (create & edit)
     *  - GST_No__c is required when UnRegistered_Business__c is false/unchecked
     *  - Email must be present and have a simple valid format
     *  - Mobile (MobilePhone or Mobile) must be present
     *  - LeadSource must be present
     *  - Vendor/Principal must have >= 1 entry (EXCEPT: not required for new records OR when editing with Status = "Contacted")
     *  - When Status = "Contacted":
     *      • Industry is required
     *      • Customer_Type__c (Type of Customer) is required
     *      • Address is required
     *  - When Status = "On Hold":
     *      • Hold_Reason__c is required
     *      • Follow_Up_Date__c is required
     *
     * Note: This is a UI-side enforcement. Server-side validation (Validation Rule
     * or Apex) is recommended to enforce these constraints for API/bulk operations.
     */
    async handleSubmit(event) {
        if (this.isProgrammaticSubmit) {
            this.isProgrammaticSubmit = false;
            return;
        }

        event.preventDefault();
        this.isSaving = true;

        const form = event.target;
        const fields = { ...(event?.detail?.fields || {}) };
        const errors = [];
        const relatedVendorsJson = this.getRelatedVendorsValueForDuplicateCheck();

        if (relatedVendorsJson !== null || this.hasSelectionChanges) {
            fields.Related_Vendors__c = relatedVendorsJson;
        }

        // Normalize landline before save with STD code resolved from city/place if needed.
        await this.applyLandlineFormat(fields);

        // Place of Supply required
        if (!fields.Place_of_Supply__c) {
            errors.push('Place of Supply is required.');
        }

        // When Place of Supply = "Not Listed", a manual city entry is required and is written to City
        if (fields.Place_of_Supply__c === 'Not Listed') {
            const manualCity = (this.notListedCity || '').trim();
            if (!manualCity) {
                errors.push('Enter the city name for "Not Listed" Place of Supply.');
            } else {
                fields.City = manualCity;
            }
        }

        // Determine unregistered state: prefer the form value, fallback to loaded record state.
        const unregistered = typeof fields.UnRegistered_Business__c !== 'undefined'
            ? (fields.UnRegistered_Business__c === true || fields.UnRegistered_Business__c === 'true')
            : this.isUnregistered;

        // GST required only when UnRegistered_Business__c is not checked
        if (!unregistered && !fields.GST_No__c) {
            errors.push('GST Number is required when "UnRegistered Business" is not checked.');
        }

        // Email validation (basic)
        if (!fields.Email) {
            errors.push('Email is required.');
        } else {
            const email = String(fields.Email || '');
            const emailRe = /^\S+@\S+\.\S+$/;
            if (!emailRe.test(email)) errors.push('Email format appears invalid.');
        }

        // Mobile: try common field API names used on Lead layouts
        const mobileVal = fields.MobilePhone || fields.Mobile || fields.Mobilephone || fields.Mobile_Phone__c;
        if (!mobileVal) {
            errors.push('Mobile is required.');
        }

        // Lead Source
        if (!fields.LeadSource) {
            errors.push('Lead Source is required.');
        }

        // Vendor / Principal selection (UI child component should emit existing selections on edit)
        const vendors = Array.isArray(this.pendingSelections) ? this.pendingSelections : [];
        const isNewRecord = !this.recordId;
        
        // Get Status value from fields or directly from the input field
        let status = fields.Status || '';
        if (!status) {
            const statusField = this.template.querySelector('lightning-input-field[field-name="Status"]');
            if (statusField && statusField.value) {
                status = statusField.value;
            }
        }
        
        // Vendor is NOT required for:
        // 1. New records (any stage)
        // 2. Edit records when Status = "Contacted"
        const skipVendorValidation = isNewRecord || status !== 'Contacted';
        
        if (!skipVendorValidation && (!vendors || vendors.length === 0)) {
            const vendorMsg = 'At least one Vendor / Principal must be selected.';
            errors.push(vendorMsg);
            // expose vendor UI state for template: show top-page error
            this.vendorError = vendorMsg;
        } else {
            this.vendorError = '';
        }

        // Stage-specific validation: "Contacted" stage requirements
        if (status === 'Contacted') {

            // Industry required
            if (!fields.Industry) {
                errors.push('Industry is required for Contacted stage.');
            }

            // Type of Customer required
            if (!fields.Customer_Type__c) {
                errors.push('Type of Customer is required for Contacted stage.');
            }


            // Address required (check Street field as it's typically the primary address field)
            const addressVal = fields.Street || fields.Address;
            if (!addressVal) {
                errors.push('Address is required for Contacted stage.');
            }
        }

        // Stage-specific validation: "On Hold" stage requirements
        if (status === 'On Hold') {
            // Hold Reason required
            if (!fields.Hold_Reason__c) {
                errors.push('Hold Reason is required for On Hold stage.');
            }

            // Follow Up Date required
            if (!fields.Follow_Up_Date__c) {
                errors.push('Follow Up Date is required for On Hold stage.');
            }
        }

        // Stage-specific validation: "New" stage requirements
        const isNewStage = status === 'New' || (!this.recordId && !status);
        if (isNewStage) {
            if (!fields.Department__c) {
                errors.push('Department is required for New stage.');
            }
            if (!fields.Job_Title__c) {
                errors.push('Designation is required for New stage.');
            }
            if (!fields.Purchase_Plan__c) {
                errors.push('Purchase Plan is required for New stage.');
            }
        }

        if (errors.length > 0) {
            // Prevent native submit and show consolidated message
            event.preventDefault();
            this.isSaving = false;
            // Format errors with dynamic numbering, one per line
            const numberedErrors = errors.map((err, idx) => `${idx + 1}. ${err}`).join('\n\n');
            this._toastSticky('Error', numberedErrors, 'error');

            // Focus the first missing field where possible
            const firstError = errors[0];
            let focusFieldName = null;
            if (firstError.includes('Place of Supply')) focusFieldName = 'Place_of_Supply__c';
            else if (firstError.includes('GST Number')) focusFieldName = 'GST_No__c';
            else if (firstError.includes('Email')) focusFieldName = 'Email';
            else if (firstError.includes('Mobile')) focusFieldName = 'MobilePhone';
            else if (firstError.includes('Lead Source')) focusFieldName = 'LeadSource';
            else if (firstError.includes('Industry')) focusFieldName = 'Industry';
            else if (firstError.includes('Type of Customer')) focusFieldName = 'Customer_Type__c';
            else if (firstError.includes('Address')) focusFieldName = 'Street';
            else if (firstError.includes('Hold Reason')) focusFieldName = 'Hold_Reason__c';
            else if (firstError.includes('Follow Up Date')) focusFieldName = 'Follow_Up_Date__c';
            else if (firstError.includes('Department')) focusFieldName = 'Department__c';
            else if (firstError.includes('Designation')) focusFieldName = 'Job_Title__c';
            else if (firstError.includes('Purchase Plan')) focusFieldName = 'Purchase_Plan__c';

            if (focusFieldName) {
                // Attempt to focus the lightning-input-field; may not support reportValidity,
                // but focusing helps the user locate the field.
                const el = this.template.querySelector(`lightning-input-field[field-name="${focusFieldName}"]`);
                if (el && typeof el.focus === 'function') {
                    try { el.focus(); } catch (ignore) { /* best-effort */ }
                }
            }
            return;
        }

        try {
            const duplicateResult = await validateLeadDuplicate({
                recordId: this.recordId || null,
                firstName: fields.FirstName || null,
                lastName: fields.LastName || null,
                email: fields.Email || null,
                phone: fields.Phone || null,
                mobilePhone: fields.MobilePhone || fields.Mobile || fields.Mobilephone || fields.Mobile_Phone__c || null,
                relatedVendorsJson
            });
            if (duplicateResult?.isDuplicate) {
                this.isSaving = false;
                this.pendingSubmitFields = { ...fields };
                this.duplicateRecordId = duplicateResult.duplicateRecordId || duplicateResult.duplicateLeadId || null;
                this.duplicateObjectApiName = duplicateResult.duplicateObjectApiName || 'Lead';
                this.duplicateRecordName = duplicateResult.duplicateRecordName
                    || duplicateResult.duplicateLeadName
                    || `Existing ${this.duplicateRecordLabel}`;
                this.duplicateMessage = duplicateResult.message || 'Duplicate record found.';
                this.showDuplicateModal = true;
                return;
            }
        } catch (error) {
            this.isSaving = false;
            this._toastSticky('Error', this._errMsg(error), 'error');
            return;
        }

        // Expand compound Name field into individual sub-fields.
        // Salesforce returns PascalCase keys (Salutation, FirstName, LastName).
        if (fields.Name && typeof fields.Name === 'object') {
            const n = fields.Name;
            fields.Salutation = n.Salutation ?? n.salutation ?? null;
            fields.FirstName  = n.FirstName  ?? n.firstName  ?? null;
            fields.LastName   = n.LastName   ?? n.lastName   ?? null;
            delete fields.Name;
        }

        // Expand compound Address field — form.submit() requires individual sub-fields
        // (Street, City, StateCode, PostalCode, CountryCode), not the compound object.
        // Without this, any top-level fields.City we set (e.g. the "Not Listed" manual entry)
        // is overwritten by the compound payload.
        const manualCityForNotListed = (fields.Place_of_Supply__c === 'Not Listed')
            ? (this.notListedCity || '').trim()
            : '';
        if (fields.Address && typeof fields.Address === 'object') {
            const addr = fields.Address;
            fields.Street      = addr.Street      ?? null;
            fields.City        = manualCityForNotListed || (addr.City ?? null);
            fields.StateCode   = addr.StateCode   ?? null;
            fields.PostalCode  = addr.PostalCode  ?? null;
            fields.CountryCode = addr.CountryCode ?? null;
            delete fields.Address;
        } else if (manualCityForNotListed) {
            fields.City = manualCityForNotListed;
        }

        this.isProgrammaticSubmit = true;
        form.submit(fields);
    }

    async applyLandlineFormat(fields) {
        if (!fields) {
            return;
        }

        const phoneValue = fields.Phone;
        if (!this.hasFieldValue(phoneValue)) {
            return;
        }

        const stdCode = await this.resolveStdCode(fields);
        const formattedPhone = this.buildPhoneWithStd(phoneValue, stdCode);
        if (this.hasFieldValue(formattedPhone)) {
            fields.Phone = formattedPhone;
        }
    }

    async resolveStdCode(values) {
        const cityOrPlaceValue = values.City;

        if (this.hasFieldValue(cityOrPlaceValue)) {
            try {
                const mappedStdCode = await getStdCodeByCityName({ cityName: cityOrPlaceValue });
                if (this.hasFieldValue(mappedStdCode)) {
                    return mappedStdCode;
                }
            } catch (error) {
                // Use entered STD code as fallback.
            }
        }

        return values.STD_Code__c;
    }

    buildPhoneWithStd(phoneRaw, stdCodeRaw) {
        const stdCode = this.onlyDigits(stdCodeRaw);
        const localPhone = this.extractLocalPhoneNumber(phoneRaw, stdCode);

        if (!this.hasFieldValue(stdCode) || stdCode === INDIA_COUNTRY_CODE || !this.hasFieldValue(localPhone)) {
            return phoneRaw;
        }

        return '+' + INDIA_COUNTRY_CODE + '-' + stdCode + '-' + localPhone;
    }

    extractLocalPhoneNumber(phoneRaw, stdCodeRaw) {
        const digits = this.onlyDigits(phoneRaw);
        const stdCode = this.onlyDigits(stdCodeRaw);

        if (!this.hasFieldValue(digits) || !this.hasFieldValue(stdCode)) {
            return digits;
        }

        const countryPlusStd = INDIA_COUNTRY_CODE + stdCode;
        if (digits.startsWith(countryPlusStd) && digits.length > countryPlusStd.length) {
            return digits.substring(countryPlusStd.length);
        }
        if (digits.startsWith(stdCode) && digits.length > stdCode.length) {
            return digits.substring(stdCode.length);
        }
        if (digits.startsWith(INDIA_COUNTRY_CODE) && digits.length > INDIA_COUNTRY_CODE.length) {
            return digits.substring(INDIA_COUNTRY_CODE.length);
        }
        return digits;
    }

    onlyDigits(rawValue) {
        if (!this.hasFieldValue(rawValue)) {
            return null;
        }
        return String(rawValue).replace(/[^0-9]/g, '');
    }

    hasFieldValue(value) {
        if (value === null || value === undefined) {
            return false;
        }
        if (typeof value === 'string') {
            return value.trim() !== '';
        }
        if (Array.isArray(value)) {
            return value.length > 0;
        }
        return true;
    }

    /**
     * Fired by lightning-record-edit-form after a successful save.
     *
     * New mode: event.detail.id = newly inserted Lead Id.
     * Edit mode: event.detail.id = existing Lead Id (also set on update).
     * isNewRecord uses !this.recordId (@api prop) — null on New, populated on Edit.
     *
     * Apex signature: saveSelections(Id leadId, String selectionsJson)
     * Selections serialised to JSON string to match the String parameter type.
     * JSON.parse(JSON.stringify(...)) already applied in handleSelectionsChange
     * to strip LWC Proxy wrappers — pendingSelections is always a plain array here.
     */
    async handleSuccess(event) {
        const savedId     = event.detail?.id;
        const leadId      = savedId || this.recordId;
        const isNewRecord = !this.recordId;
        const selections  = Array.isArray(this.pendingSelections) ? this.pendingSelections : [];

        // New + no vendors selected → skip (nothing to insert or delete)
        // Edit → only save vendor selections when the child component actually changed them
        // This prevents unrelated Lead edits (for example Status = "On Hold")
        // from sending an empty array and deleting all existing Related_Vendor__c records.
        const shouldSave = isNewRecord
            ? selections.length > 0
            : this.hasSelectionChanges;

        if (shouldSave) {
            try {
                await saveSelections({
                    leadId,
                    selectionsJson : JSON.stringify(selections)
                });
            } catch (e) {
                this._toast(
                    'Warning',
                    'Lead saved but vendor selections could not be saved: ' + this._errMsg(e),
                    'warning'
                );
            }
        }

        this._toast('Success', 'Lead saved successfully', 'success');
        this.isSaving = false;
        this.pendingSelections = [];
        this.hasSelectionChanges = false;
        this._goToView(leadId);
    }

    handleError(event) {
        console.error('[leadRecordForm] handleError', event.detail);
        this.isSaving = false;
        
        const errors = [];
        const detail = event.detail;
        
        // Extract errors from various possible structures
        if (detail?.output?.errors && Array.isArray(detail.output.errors)) {
            // Page-level errors
            detail.output.errors.forEach(err => {
                if (err.message) errors.push(err.message);
            });
        }
        
        if (detail?.output?.fieldErrors) {
            // Field-level errors (object with field names as keys)
            Object.keys(detail.output.fieldErrors).forEach(fieldName => {
                const fieldErrors = detail.output.fieldErrors[fieldName];
                if (Array.isArray(fieldErrors)) {
                    fieldErrors.forEach(err => {
                        if (err.message) errors.push(err.message);
                    });
                }
            });
        }
        
        // Fallback to generic error message if present
        if (errors.length === 0) {
            const fallbackMsg = detail?.detail || detail?.message || 'Save failed. Please check the highlighted fields.';
            errors.push(fallbackMsg);
        }
        
        // Format with dynamic numbering, one per line
        const numberedErrors = errors.map((err, idx) => `${idx + 1}. ${err}`).join('\n\n');
        this._toastSticky('Error', numberedErrors, 'error');
    }

    handleCancel() {
        this.closeDuplicateModal();

        if (this.isSaving) {
            return;
        }

        if (this.recordId) {
            this._goToView(this.recordId);
        } else {
            this[NavigationMixin.Navigate]({
                type       : 'standard__objectPage',
                attributes : { objectApiName: this.objectApiName, actionName: 'list' },
                state      : { filterName: 'Recent' }
            });
        }
    }

    closeDuplicateModal() {
        this.showDuplicateModal = false;
        this.duplicateRecordId = null;
        this.duplicateRecordName = '';
        this.duplicateObjectApiName = 'Lead';
        this.duplicateMessage = '';
        this.pendingSubmitFields = null;
    }

    handleDuplicateCreate() {
        if (!this.isOpportunityDuplicate || !this.pendingSubmitFields) {
            return;
        }

        const form = this.template.querySelector('lightning-record-edit-form');
        if (!form) {
            this._toastSticky('Error', 'Unable to continue the save from the duplicate prompt.', 'error');
            return;
        }

        const fields = { ...this.pendingSubmitFields };
        this.closeDuplicateModal();
        this.isSaving = true;
        // Expand compound Name field into individual sub-fields.
        // Salesforce returns PascalCase keys (Salutation, FirstName, LastName).
        if (fields.Name && typeof fields.Name === 'object') {
            const n = fields.Name;
            fields.Salutation = n.Salutation ?? n.salutation ?? null;
            fields.FirstName  = n.FirstName  ?? n.firstName  ?? null;
            fields.LastName   = n.LastName   ?? n.lastName   ?? null;
            delete fields.Name;
        }
        const manualCityForNotListed = (fields.Place_of_Supply__c === 'Not Listed')
            ? (this.notListedCity || '').trim()
            : '';
        if (fields.Address && typeof fields.Address === 'object') {
            const addr = fields.Address;
            fields.Street      = addr.Street      ?? null;
            fields.City        = manualCityForNotListed || (addr.City ?? null);
            fields.StateCode   = addr.StateCode   ?? null;
            fields.PostalCode  = addr.PostalCode  ?? null;
            fields.CountryCode = addr.CountryCode ?? null;
            delete fields.Address;
        } else if (manualCityForNotListed) {
            fields.City = manualCityForNotListed;
        }
        this.isProgrammaticSubmit = true;
        form.submit(fields);
    }

    getRelatedVendorsValueForDuplicateCheck() {
        if (Array.isArray(this.pendingSelections) && this.pendingSelections.length > 0) {
            return JSON.stringify(this.pendingSelections);
        }
        if (this.hasSelectionChanges) {
            return null;
        }
        return this.currentRelatedVendorsValue || null;
    }

    // ── Private — layout parsing ─────────────────────────────────────────

    _buildSections(layoutData) {
        const rawSections = this._extractSections(layoutData);
        const seen = new Set();

        return rawSections.map((section, si) => {
            const leftFields  = [];
            const rightFields = [];

            const rows = section?.layoutRows || section?.rows || [];
            rows.forEach((row, ri) => {
                const items = row?.layoutItems || row?.items || [];
                items.forEach((item, col) => {
                    const itemRequired = !!item?.required;
                    const components = item?.layoutComponents || item?.components || [];
                    components.forEach(comp => {
                        // Normalize api name: some layout components include object prefix (e.g. Lead.GST_No__c)
                        const rawApi = comp?.apiName || comp?.fieldApiName;
                        if (!rawApi) return;
                        const apiName = rawApi.includes('.') ? rawApi.split('.').pop() : rawApi;
                        if (!apiName || EXCLUDED_FIELDS.has(apiName)) return;

                        // Expand the compound Address field into individual sub-fields so we can
                        // independently hide City when Place of Supply = "Not Listed".
                        if (apiName === 'Address') {
                            const addressSubs = ['Street', 'City', 'StateCode', 'PostalCode', 'CountryCode'];
                            addressSubs.forEach(sub => {
                                if (seen.has(sub) || EXCLUDED_FIELDS.has(sub)) return;
                                seen.add(sub);
                                const subField = {
                                    key: `${si}-${ri}-${col}-${sub}`,
                                    apiName: sub,
                                    required: itemRequired && sub === 'Street',
                                    isPlaceOfSupply: false,
                                    isCity: sub === 'City',
                                    isHidden: sub === 'City' && this.placeOfSupplyValue === 'Not Listed',
                                    value: this.prefill[sub]
                                };
                                if (col === 0) leftFields.push(subField);
                                else           rightFields.push(subField);
                            });
                            return;
                        }

                        if (seen.has(apiName)) return;
                        seen.add(apiName);
                        const isCity = apiName === 'City';
                        const field = {
                            key: `${si}-${ri}-${col}-${apiName}`,
                            apiName,
                            required: itemRequired || this._isFieldRequired(apiName),
                            isPlaceOfSupply: apiName === 'Place_of_Supply__c',
                            isCity,
                            isHidden: isCity && this.placeOfSupplyValue === 'Not Listed',
                            value: this.prefill[apiName]
                        }; 
                        if (col === 0) leftFields.push(field);
                        else           rightFields.push(field);
                    });
                });
            });

            return {
                key       : `section-${si}`,
                heading   : section?.heading || section?.label || '',
                leftFields,
                rightFields
            };
        }).filter(s => s.leftFields.length > 0 || s.rightFields.length > 0);
    }

    _extractSections(layoutData) {
        if (Array.isArray(layoutData?.sections))       return layoutData.sections;
        if (Array.isArray(layoutData?.layoutSections)) return layoutData.layoutSections;

        const objectLayouts = layoutData?.layouts?.[this.objectApiName];
        if (!objectLayouts) return [];

        const rtId      = this.effectiveRecordTypeId || Object.keys(objectLayouts)[0];
        const rtLayouts = objectLayouts[rtId]        || objectLayouts[Object.keys(objectLayouts)[0]];
        const byType    = rtLayouts?.Full            || rtLayouts;
        const byMode    = byType?.[this._layoutMode] || byType?.Edit || byType?.Create || byType;
        return byMode?.sections || byMode?.layoutSections || [];
    }

    // ── Private — helpers ────────────────────────────────────────────────

    _goToView(leadId) {
        this[NavigationMixin.Navigate]({
            type       : 'standard__recordPage',
            attributes : { recordId: leadId, objectApiName: this.objectApiName, actionName: 'view' }
        });
    }

    _toast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    _toastSticky(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ 
            title, 
            message, 
            variant,
        }));
    }

    _decodeRtId(inContextOfRef) {
        if (!inContextOfRef) return null;
        try {
            let enc = inContextOfRef;
            if (enc.startsWith('1.')) enc = enc.substring(2);
            const decoded = JSON.parse(atob(enc));
            return decoded?.attributes?.recordTypeId || decoded?.state?.recordTypeId || null;
        } catch (e) {
            return null;
        }
    }

    _errMsg(e) {
        if (!e)                                           return 'Unknown error';
        if (Array.isArray(e.body))                        return e.body.map(x => x.message).join('; ');
        if (e.body && typeof e.body.message === 'string') return e.body.message;
        if (typeof e.message === 'string')                return e.message;
        return JSON.stringify(e);
    }
}