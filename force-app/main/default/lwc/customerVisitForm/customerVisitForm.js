// customerVisitForm.js — NEW + EDIT (single component)
import { LightningElement, track, wire, api } from 'lwc';
import { NavigationMixin }                     from 'lightning/navigation';
import { ShowToastEvent }                      from 'lightning/platformShowToastEvent';
import { getRecord, getFieldValue }            from 'lightning/uiRecordApi';
import { getObjectInfo, getPicklistValues }    from 'lightning/uiObjectInfoApi';

import searchAccounts              from '@salesforce/apex/CustomerVisitFormController.searchAccounts';
import getContactsByAccount        from '@salesforce/apex/CustomerVisitFormController.getContactsByAccount';
import searchAllContacts            from '@salesforce/apex/CustomerVisitFormController.searchAllContacts';
import reparentContact              from '@salesforce/apex/CustomerVisitFormController.reparentContact';
import saveCustomerVisit           from '@salesforce/apex/CustomerVisitFormController.saveCustomerVisit';
import saveVisitWithNewAccount      from '@salesforce/apex/CustomerVisitFormController.saveVisitWithNewAccount';
import saveVisitWithNewContact      from '@salesforce/apex/CustomerVisitFormController.saveVisitWithNewContact';
import saveVisitWithExistingDelta   from '@salesforce/apex/CustomerVisitFormController.saveVisitWithExistingDelta';
import updateCustomerVisit          from '@salesforce/apex/CustomerVisitFormController.updateCustomerVisit';
import checkDuplicate              from '@salesforce/apex/CustomerVisitFormController.checkDuplicate';
import getTempContact                from '@salesforce/apex/CustomerVisitFormController.getTempContact';
import getTempForVisit               from '@salesforce/apex/CustomerVisitFormController.getTempForVisit';
import getVisitRecord                from '@salesforce/apex/CustomerVisitFormController.getVisitRecord';
import getAddressPicklistOptions     from '@salesforce/apex/CustomerVisitFormController.getAddressPicklistOptions';

import USER_ID         from '@salesforce/user/Id';
import MANAGER_ID      from '@salesforce/schema/User.ManagerId';
import CV_OBJECT      from '@salesforce/schema/Customer_Visit__c';
import INDUSTRY_FIELD from '@salesforce/schema/Customer_Visit__c.Industry__c';
import SUB_INDUSTRY_FIELD from '@salesforce/schema/Customer_Visit__c.Sub_Industry__c';

// Sub-industry options keyed by Industry value (sourced from Account.Sub_Industry__c picklist metadata)

const SEARCH_DELAY = 400;

export default class CustomerVisitForm extends NavigationMixin(LightningElement) {

    // ── recordId — dual-gate pattern ─────────────────────────────────────────
    // Handles two scenarios:
    //  • Platform injection (RecordPage): setter fires BEFORE connectedCallback
    //  • Aura→LWC interop: connectedCallback fires BEFORE setter
    // The _isConnected + _loadTriggered flags ensure the load runs exactly once
    // regardless of which arrives first.
    _recordId;
    _isConnected    = false;
    _loadTriggered  = false;

    @api
    get recordId() { return this._recordId; }
    set recordId(value) {
        this._recordId = value;
        // Aura case: component already connected, setter arrives late
        if (this._isConnected && value && !this._loadTriggered) {
            this._loadTriggered = true;
            this._loadExistingRecord();
        }
    }

    // ── Account search ────────────────────────────────────────────────────────
    @track searchTerm      = '';
    @track accountResults  = [];
    @track showDropdown    = false;
    @track isSearching     = false;
    @track selectedAccount = {};

    // ── Contact picker ────────────────────────────────────────────────────────
    @track contactSearchTerm   = '';
    @track contactResults      = [];
    @track _allContacts        = [];
    @track showContactDropdown = false;
    @track selectedContact     = {};
    @track searchAllContactsMode = false;
    @track _isContactSearching   = false;
    _contactSearchTimer = null;
    _contactNeedsReparent = false;

    // ── New account modal ─────────────────────────────────────────────────────
    @track showModal          = false;
    @track showNewAccountForm = false;
    @track duplicateInfo      = null;   // { accountId, accountName, contactId, contactName }
    @track newAccData = {
        accountName: '',
        street: '', city: '', province: '', postalCode: '', country: '',
        industry: '', subIndustry: '',
        salutation: '', firstName: '', lastName: '', contactNumber: '', email: '',
        designation: '', department: '',
        gstNumber: '', unRegisteredGst: false,
        typeOfCustomer: '',
    };

    typeOfCustomerOptions = [
        { label: 'Academia-Private',    value: 'Academia-Private' },
        { label: 'Academia-Government', value: 'Academia-Government' },
        { label: 'Private',             value: 'Private' },
        { label: 'Government',          value: 'Government' },
        { label: 'Dealer',              value: 'Dealer' },
    ];

    // ── Visit form ────────────────────────────────────────────────────────────
    @track formData = {
        companyName    : '',
        contactName    : '',
        salutation     : '',
        firstName      : '',
        lastName       : '',
        designation    : '',
        department     : '',
        phone          : '',
        email          : '',
        industry       : '',
        subIndustry    : '',
        followUpDate   : '',
        demoVisit      : false,
        visitNotes     : '',
        gstNumber      : '',
        unRegisteredGst: false,
        typeOfCustomer : '',
        // Address — only used when an existing Account has empty address fields
        // the user fills in; routed through delta path on save.
        street         : '',
        city           : '',
        stateCode      : '',
        postalCode     : '',
        countryCode    : '',
    };

    // ── UI flags ──────────────────────────────────────────────────────────────
    @track isSaving       = false;
    @track isLoading      = false;
    @track showSuccess    = false;
    @track countryOptions   = [];
    @track _statesByCountry = {};
    @track successMessage = '';
    @track _accFocused    = false;
    @track _conFocused    = false;

    _searchTimer    = null;
    _salesManagerId = null;
    @track filteredSubIndustries = [];

    // Snapshot of which Account/Contact fields were EMPTY at selection time.
    // Empty → user may fill them in; filled → field is locked.
    // Used both for per-field disable bindings and for dirty detection on save.
    @track _accEmptyAtSelect = {
        industry: false, subIndustry: false, typeOfCustomer: false, gstNumber: false,
        street: false, city: false, stateCode: false, postalCode: false, countryCode: false,
    };
    @track _conEmptyAtSelect = {
        salutation: false, firstName: false, lastName: false,
        designation: false, department: false,
        phone: false, email: false,
    };

    // ── Wire: object info (needed for recordTypeId) ───────────────────────────
    // ── Wire: object info + Industry picklist from Customer_Visit__c ──────────
    @wire(getObjectInfo, { objectApiName: CV_OBJECT })
    objectInfo;

    @wire(getPicklistValues, {
        recordTypeId: '$objectInfo.data.defaultRecordTypeId',
        fieldApiName: INDUSTRY_FIELD
    })
    industryPicklist;
    @wire(getPicklistValues, {
        recordTypeId: '$objectInfo.data.defaultRecordTypeId',
        fieldApiName: SUB_INDUSTRY_FIELD
    })
    subIndustryPicklist;

    // ── Wire: manager Id ──────────────────────────────────────────────────────
    @wire(getRecord, { recordId: USER_ID, fields: [MANAGER_ID] })
    wiredUser({ data, error }) {
        if (data) {
            this._salesManagerId = getFieldValue(data, MANAGER_ID);
            console.log('Manager ID:', this._salesManagerId);
        }
        if (error) console.error('Wire error:', error);
    }

    // ── Lifecycle ─────────────────────────────────────────────────────────────
    connectedCallback() {
        this._isConnected = true;
        if (this._recordId && !this._loadTriggered) {
            this._loadTriggered = true;
            this._loadExistingRecord();
        }
        getAddressPicklistOptions()
            .then(result => {
                this.countryOptions   = result?.countries || [];
                this._statesByCountry = result?.statesByCountry || {};
            })
            .catch(() => {});
    }

    _loadExistingRecord() {
        this.isLoading = true;
        getVisitRecord({ recordId: this.recordId })
            .then(rec => {
                const SALUTATIONS = ['Mr.', 'Mrs.', 'Ms.', 'Dr.', 'Prof.'];
                const rawName = (rec.Contact__r?.Name || rec.Contact_Person__c || '').trim();

                // Prefer direct Contact fields when a real contact is linked;
                // fall back to splitting Contact_Person__c for legacy/unlinked records.
                let editSal, editFirst, editLast;
                let editDept = '';
                if (rec.Contact__c && rec.Contact__r) {
                    editSal   = rec.Contact__r.Salutation || '';
                    editFirst = rec.Contact__r.FirstName  || '';
                    editLast  = rec.Contact__r.LastName   || '';
                    editDept  = rec.Contact__r.Department || '';
                } else {
                    const nameParts = rawName.split(/\s+/);
                    editSal   = SALUTATIONS.includes(nameParts[0]) ? nameParts.shift() : '';
                    editLast  = nameParts.length > 1 ? nameParts.pop() : '';
                    editFirst = nameParts.join(' ');
                }

                this.formData = {
                    companyName    : rec.Company_Name__c     || '',
                    contactName    : rawName,
                    salutation     : editSal,
                    firstName      : editFirst,
                    lastName       : editLast,
                    designation    : rec.Designation__c      || '',
                    department     : editDept,
                    phone          : rec.Phone__c            || '',
                    email          : rec.Email__c            || '',
                    industry       : rec.Industry__c         || '',
                    subIndustry    : rec.Sub_Industry__c     || '',
                    followUpDate   : rec.Follow_Up_Date__c   || '',
                    demoVisit      : rec.Demo__c             || false,
                    visitNotes     : rec.Visit_Notes__c      || '',
                    gstNumber      : rec.GST_Number__c       || '',
                    unRegisteredGst: rec.Unregistered__c || false,
                    typeOfCustomer : rec.Type_of_Customer__c || '',
                };

                if (rec.Account__c) {
                    // ── Real account: restore picker + contacts ────────────────
                    const accUnregistered = rec.Account__r?.UnRegistered_Business__c || false;
                    const accGst          = accUnregistered ? '' : (rec.Account__r?.Billing_GST__c || '');
                    // Prefer CV-saved values; fall back to live Account fields for legacy records
                    this.formData = {
                        ...this.formData,
                        gstNumber      : this.formData.gstNumber       || accGst,
                        unRegisteredGst: this.formData.unRegisteredGst || accUnregistered,
                        typeOfCustomer : this.formData.typeOfCustomer  || rec.Account__r?.Account_Type__c || '',
                        street         : rec.Account__r?.BillingStreet      || '',
                        city           : rec.Account__r?.BillingCity        || '',
                        stateCode      : rec.Account__r?.BillingStateCode   || '',
                        postalCode     : rec.Account__r?.BillingPostalCode  || '',
                        countryCode    : rec.Account__r?.BillingCountryCode || '',
                    };
                    this.selectedAccount = {
                        id          : rec.Account__c,
                        name        : rec.Account__r ? rec.Account__r.Name              : rec.Company_Name__c,
                        address     : rec.Account__r ? rec.Account__r.BillingStreet     : '',
                        city        : rec.Account__r ? rec.Account__r.BillingCity       : '',
                        state       : rec.Account__r ? rec.Account__r.BillingState      : '',
                        postalCode  : rec.Account__r ? rec.Account__r.BillingPostalCode : '',
                        country     : rec.Account__r ? rec.Account__r.BillingCountry    : '',
                        accountType : rec.Account__r ? rec.Account__r.Account_Type__c   : '',
                        unregistered: accUnregistered,
                    };

                    getContactsByAccount({ accountId: rec.Account__c })
                        .then(c => {
                            this._allContacts   = c;
                            this.contactResults = c;
                            if (rec.Contact__c) {
                                const found = c.find(x => x.id === rec.Contact__c);
                                if (found) {
                                    this.selectedContact = found;
                                    // Fallback: top up formData from the wrapper for any field
                                    // the CV record / Contact lookup didn't populate.
                                    this.formData = {
                                        ...this.formData,
                                        salutation : this.formData.salutation  || found.salutation || '',
                                        firstName  : this.formData.firstName   || found.firstName  || '',
                                        lastName   : this.formData.lastName    || found.lastName   || '',
                                        phone      : this.formData.phone       || found.phone      || '',
                                        email      : this.formData.email       || found.email      || '',
                                        designation: this.formData.designation || found.title      || '',
                                        department : this.formData.department  || found.department || '',
                                    };
                                }
                            }
                        })
                        .catch(() => {});

                    // Overlay any Temp-CV-only fields (Department, salutation/name parts)
                    // for records whose Contact__c isn't linked yet (pending approval).
                    if (!rec.Contact__c) {
                        getTempForVisit({ cvId: this.recordId })
                            .then(tmp => {
                                if (!tmp) return;
                                this.formData = {
                                    ...this.formData,
                                    salutation : this.formData.salutation || tmp.Salutation__c    || '',
                                    firstName  : this.formData.firstName  || tmp.First_Name__c    || '',
                                    lastName   : this.formData.lastName   || tmp.Last_Name__c     || '',
                                    department : this.formData.department || tmp.Department__c    || '',
                                };
                            })
                            .catch(() => {});
                    }
                } else {
                    // ── TEMP account: look up the linked Temp record ───────────
                    getTempForVisit({ cvId: this.recordId })
                        .then(tmp => {
                            if (!tmp) return;
                            const tmpAddr = tmp.AddressNew__c || {};
                            this.selectedAccount = {
                                id         : tmp.Id,
                                name       : tmp.Account_Name__c || rec.Company_Name__c,
                                address    : tmpAddr.street      || tmp.AddressNew__Street__s      || '',
                                city       : tmpAddr.city        || tmp.AddressNew__City__s        || '',
                                state      : tmpAddr.state       || tmp.AddressNew__StateCode__s   || '',
                                postalCode : tmpAddr.postalCode  || tmp.AddressNew__PostalCode__s  || '',
                                country    : tmpAddr.country     || tmp.AddressNew__CountryCode__s || '',
                                accountType: tmp.Type_of_Customer__c || '',
                                source     : 'TEMP',
                            };
                            // Restore GST + contact name parts from temp record (source of truth)
                            const tmpFullName = [tmp.Salutation__c, tmp.First_Name__c, tmp.Last_Name__c].filter(Boolean).join(' ');
                            this.formData = {
                                ...this.formData,
                                salutation     : tmp.Salutation__c  || this.formData.salutation,
                                firstName      : tmp.First_Name__c  || this.formData.firstName,
                                lastName       : tmp.Last_Name__c   || this.formData.lastName,
                                department     : tmp.Department__c  || '',
                                gstNumber      : tmp.GST_Number__c  || rec.GST_Number__c  || '',
                                unRegisteredGst: tmp.Unregistered__c || rec.Unregistered__c || false,
                                typeOfCustomer : this.formData.typeOfCustomer || tmp.Type_of_Customer__c || '',
                            };
                            // Restore synthetic contact from the Temp record fields
                            const tempContact = {
                                id        : tmp.Id,
                                name      : tmpFullName || rec.Contact_Person__c || '',
                                phone     : tmp.Contact_Number__c || rec.Phone__c          || '',
                                email     : tmp.Email__c          || rec.Email__c          || '',
                                title     : tmp.Designation__c    || rec.Designation__c    || '',
                                department: tmp.Department__c     || '',
                            };
                            this._allContacts    = [tempContact];
                            this.contactResults  = [tempContact];
                            this.selectedContact = tempContact;
                        })
                        .catch(() => {});
                }
            })
            .catch(e => this.showToast('Error',
                e.body?.message || 'Failed to load record.', 'error'))
            .finally(() => { this.isLoading = false; });
    }

    // ── Getters ───────────────────────────────────────────────────────────────

    get isEditMode()        { return !!this.recordId; }
    get hasAccount()        { return !!this.selectedAccount.id || this.selectedAccount.source === 'NEW_ACCOUNT'; }

    // Read-only address shown on the main form: pulled from the selected Account
    // (existing path) or the New Account modal data (new path).
    get addressDisplay() {
        if (this.selectedAccount.source === 'NEW_ACCOUNT') {
            return {
                street    : this.newAccData.street     || '',
                city      : this.newAccData.city       || '',
                state     : this.newAccData.province   || '',
                postalCode: this.newAccData.postalCode || '',
                country   : this.newAccData.country    || '',
            };
        }
        return {
            street    : this.selectedAccount.address    || '',
            city      : this.selectedAccount.city       || '',
            state     : this.selectedAccount.state      || '',
            postalCode: this.selectedAccount.postalCode || '',
            country   : this.selectedAccount.country    || '',
        };
    }
    get hasContact()        { return !!this.selectedContact.id; }
    get showVisitSections() { return this.hasAccount; }

    // Existing account from search (real or TEMP) — lock account info fields
    get isExistingAccount() {
        return !!this.selectedAccount.id && this.selectedAccount.source !== 'NEW_ACCOUNT';
    }
    // Existing contact selected from picker — lock contact info fields
    get isExistingContact() {
        return !!this.selectedContact.id;
    }

    // Per-field disable getters.
    // Rule: in edit mode → everything locked.
    //        New mode + existing record → disable only if the field had a value at selection time.
    //        New mode + new account/contact → editable.
    get disableIndustry()       { return this.isEditMode || (this.isExistingAccount && !this._accEmptyAtSelect.industry); }
    get disableTypeOfCustomer() { return this.isEditMode || (this.isExistingAccount && !this._accEmptyAtSelect.typeOfCustomer); }
    // GST + UnRegistered: locked only if the existing Account already has a GST or is flagged unregistered.
    // Empty GST → editable (filling it in routes through delta approval).
    get disableGst()            { return this.isEditMode || (this.isExistingAccount && !this._accEmptyAtSelect.gstNumber); }
    get disableUnRegistered()   { return this.isEditMode || (this.isExistingAccount && !this._accEmptyAtSelect.gstNumber); }

    // Salutation/First/Last name always editable — per client request (Arun), salespeople need to fix
    // malformed legacy names like "MR.Nagendra" in the last-name field on existing contacts.
    get disableSalutation()  { return false; }
    get disableFirstName()   { return false; }
    get disableLastName()    { return false; }
    get disableDesignation() { return this.isEditMode || (this.isExistingContact && !this._conEmptyAtSelect.designation); }
    get disableDepartment()  { return this.isEditMode || (this.isExistingContact && !this._conEmptyAtSelect.department); }
    // Phone + Email: locked only when the existing Contact already has a value.
    // Empty Phone/Email → editable (filling it in routes through delta approval).
    get disablePhone()       { return this.isEditMode || (this.isExistingContact && !this._conEmptyAtSelect.phone); }
    get disableEmail()       { return this.isEditMode || (this.isExistingContact && !this._conEmptyAtSelect.email); }

    // Address per-field disable: lock if value existed at selection time.
    get disableStreet()     { return this.isEditMode || (this.isExistingAccount && !this._accEmptyAtSelect.street); }
    get disableCity()       { return this.isEditMode || (this.isExistingAccount && !this._accEmptyAtSelect.city); }
    get disableStateCode()  { return this.isEditMode || (this.isExistingAccount && !this._accEmptyAtSelect.stateCode); }
    get disablePostalCode() { return this.isEditMode || (this.isExistingAccount && !this._accEmptyAtSelect.postalCode); }
    get disableCountryCode(){ return this.isEditMode || (this.isExistingAccount && !this._accEmptyAtSelect.countryCode); }

    // State options driven by selected country code (for the inline address combobox).
    get inlineStateOptions() {
        const cc = this.formData.countryCode;
        if (!cc) return [];
        return this._statesByCountry[cc] || [];
    }
    get disableStateCodeFinal() {
        return this.disableStateCode || this.inlineStateOptions.length === 0;
    }

    // Visit-details fields stay editable in both new and edit modes.
    get disableVisitFields() { return false; }

    // True if user has filled any previously-empty Account/Contact field on an
    // existing record → save must go through Temp CV approval (delta path).
    get hasDirtyDelta() {
        if (!this.isExistingAccount && !this.isExistingContact) return false;
        const t = (v) => !!(v && String(v).trim());
        if (this.isExistingAccount) {
            if (this._accEmptyAtSelect.industry       && t(this.formData.industry))       return true;
            if (this._accEmptyAtSelect.subIndustry    && t(this.formData.subIndustry))    return true;
            if (this._accEmptyAtSelect.typeOfCustomer && t(this.formData.typeOfCustomer)) return true;
            if (this._accEmptyAtSelect.gstNumber      && (t(this.formData.gstNumber) || this.formData.unRegisteredGst)) return true;
            if (this._accEmptyAtSelect.street         && t(this.formData.street))         return true;
            if (this._accEmptyAtSelect.city           && t(this.formData.city))           return true;
            if (this._accEmptyAtSelect.stateCode      && t(this.formData.stateCode))      return true;
            if (this._accEmptyAtSelect.postalCode     && t(this.formData.postalCode))     return true;
            if (this._accEmptyAtSelect.countryCode    && t(this.formData.countryCode))    return true;
        }
        if (this.isExistingContact) {
            // Salutation/First/Last are always editable (client request — fix malformed legacy names
            // like "MR.Nagendra"). Treat any change vs. the originally-selected contact as a delta.
            const norm = (v) => (v == null ? '' : String(v).trim());
            if (norm(this.formData.salutation) !== norm(this.selectedContact.salutation)) return true;
            if (norm(this.formData.firstName)  !== norm(this.selectedContact.firstName))  return true;
            if (norm(this.formData.lastName)   !== norm(this.selectedContact.lastName))   return true;
            if (this._conEmptyAtSelect.designation && t(this.formData.designation)) return true;
            if (this._conEmptyAtSelect.department  && t(this.formData.department))  return true;
            if (this._conEmptyAtSelect.phone       && t(this.formData.phone))       return true;
            if (this._conEmptyAtSelect.email       && t(this.formData.email))       return true;
        }
        return false;
    }

    get pageTitle() {
        return this.isEditMode ? 'Edit Customer Visit' : 'New Customer Visit';
    }
    get pageSubtitle() {
        return this.isEditMode
            ? 'Update the details below and save'
            : 'Search for an existing company or create a new one';
    }
    get primaryButtonLabel() {
        return this.isEditMode ? 'Save Changes' : 'Save Visit';
    }

    get gstRequired()         { return !this.formData.unRegisteredGst; }
    get modalGstRequired()    { return !this.newAccData.unRegisteredGst; }

    get hasDuplicate()        { return !!(this.duplicateInfo?.accountId || this.duplicateInfo?.contactId); }
    get dupAccountLink()      { return `/lightning/r/Account/${this.duplicateInfo?.accountId}/view`; }
    get dupContactLink()      { return `/lightning/r/Contact/${this.duplicateInfo?.contactId}/view`; }
    get dupHasContact()       { return !!this.duplicateInfo?.contactId; }

    get noAccResults() {
        return !this.isSearching && this.showDropdown
            && this.accountResults.length === 0 && this.searchTerm.length >= 2;
    }
    get noConResults() {
        return !this.isLoading && this.showContactDropdown
            && this.contactResults.length === 0;
    }
    get accComboboxClass() {
        return this.showDropdown
            ? 'slds-combobox slds-dropdown-trigger slds-dropdown-trigger_click slds-is-open'
            : 'slds-combobox slds-dropdown-trigger slds-dropdown-trigger_click';
    }
    get conComboboxClass() {
        return this.showContactDropdown
            ? 'slds-combobox slds-dropdown-trigger slds-dropdown-trigger_click slds-is-open'
            : 'slds-combobox slds-dropdown-trigger slds-dropdown-trigger_click';
    }
    get salutationOptions() {
        return [
            { label: 'Mr.',   value: 'Mr.'   },
            { label: 'Ms.',   value: 'Ms.'   },
            { label: 'Mrs.',  value: 'Mrs.'  },
            { label: 'Dr.',   value: 'Dr.'   },
            { label: 'Prof.', value: 'Prof.' },
        ];
    }

    get industryOptions() {
        console.log('industryPicklist: ', JSON.stringify(this.industryPicklist));
        const values = this.industryPicklist?.data?.values;
        if (!values) return [];
        return values.map(v => ({ label: v.label, value: v.value }));
    }

    get subIndustryOptions() {
        const data = this.subIndustryPicklist?.data;
        if (!data?.values || !this.formData.industry) return [];
        const controllingIndex = data.controllerValues[this.formData.industry];
        if (controllingIndex === undefined) return [];
        return data.values
            .filter(v => v.validFor.includes(controllingIndex))
            .map(v => ({ label: v.label, value: v.value }));
    }
    get disableSubIndustry() {
        if (this.isEditMode) return true;
        if (this.isExistingAccount && !this._accEmptyAtSelect.subIndustry) return true;
        return this.subIndustryOptions.length === 0;
    }
    get subIndustryRequired() {
        return !this.disableSubIndustry;
    }

    get disableModalSubIndustry() {
        return this.modalSubIndustryOptions.length === 0;
    }

    get disableModalState() {
        return !this.newAccData.country || this.stateOptions.length === 0;
    }

    get stateOptions() {
        const country = this.newAccData.country;
        if (!country) return [];
        return this._statesByCountry[country] || [];
    }

    get modalSubIndustryOptions() {
        const data = this.subIndustryPicklist?.data;
        if (!data?.values || !this.newAccData.industry) return [];
        const controllingIndex = data.controllerValues[this.newAccData.industry];
        if (controllingIndex === undefined) return [];
        return data.values
            .filter(v => v.validFor.includes(controllingIndex))
            .map(v => ({ label: v.label, value: v.value }));
    }

    // ── Account search handlers ───────────────────────────────────────────────

    handleSearchChange(evt) {
        this.searchTerm = evt.target.value;
        clearTimeout(this._searchTimer);
        if (!this.searchTerm || this.searchTerm.length < 2) {
            this.showDropdown = false; this.accountResults = []; return;
        }
        this.isSearching = true;
        this._searchTimer = setTimeout(() => {
            searchAccounts({ searchTerm: this.searchTerm })
                .then(r => { this.accountResults = r; this.showDropdown = true; })
                .catch(() => this.showToast('Error', 'Account search failed.', 'error'))
                .finally(() => { this.isSearching = false; });
        }, SEARCH_DELAY);
    }

    handleSearchFocus() {
        this._accFocused = true;
        if (this.accountResults.length > 0) this.showDropdown = true;
    }

    handleSearchBlur() {
        this._accFocused = false;
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        setTimeout(() => { if (!this._accFocused) this.showDropdown = false; }, 200);
    }

    handleSelectAccount(evt) {
        const id   = evt.currentTarget.dataset.id;
        const name = evt.currentTarget.dataset.name;
        const acc  = this.accountResults.find(a => a.id === id) || { id, name };

        this.selectedAccount    = acc;
        // Snapshot which Account fields were empty when picked — those become editable.
        this._accEmptyAtSelect = {
            industry      : !acc.industry,
            subIndustry   : !acc.subIndustry,
            typeOfCustomer: !acc.accountType,
            gstNumber     : !acc.gstNumber && !acc.unregistered,
            street        : !acc.address,
            city          : !acc.city,
            stateCode     : !acc.stateCode,
            postalCode    : !acc.postalCode,
            countryCode   : !acc.countryCode,
        };
        this.formData           = {
            ...this.formData,
            companyName    : name,
            industry       : acc.industry    || '',
            subIndustry    : acc.subIndustry || '',
            gstNumber      : acc.unregistered ? '' : (acc.gstNumber || ''),
            unRegisteredGst: acc.unregistered || false,
            typeOfCustomer : acc.accountType || '',
            street         : acc.address     || '',
            city           : acc.city        || '',
            stateCode      : acc.stateCode   || '',
            postalCode     : acc.postalCode  || '',
            countryCode    : acc.countryCode || '',
        };
        this.showDropdown       = false;
        this.accountResults     = [];
        this.searchTerm         = '';
        this.showNewAccountForm = false;
        this._resetContact();

        const loader = acc.source === 'TEMP'
            ? getTempContact({ tempId: id })
            : getContactsByAccount({ accountId: id });

        loader
            .then(c => { this._allContacts = c; this.contactResults = c; })
            .catch(() => { this._allContacts = []; this.contactResults = []; });
    }

    handleShowNewAccountForm() {
        this.showDropdown = false;
        this.showModal    = true;
        this.newAccData   = { ...this.newAccData, accountName: this.searchTerm };
        this.searchTerm   = '';
    }

    clearSelectedAccount() {
        this.selectedAccount    = {};
        this._accEmptyAtSelect  = { industry: false, subIndustry: false, typeOfCustomer: false, gstNumber: false, street: false, city: false, stateCode: false, postalCode: false, countryCode: false };
        this.showDropdown       = false;
        this.accountResults     = [];
        this.searchTerm         = '';
        this.showNewAccountForm = false;
        this.formData           = { ...this.formData, companyName: '', industry: '', subIndustry: '', gstNumber: '', unRegisteredGst: false, typeOfCustomer: '', street: '', city: '', stateCode: '', postalCode: '', countryCode: '' };
        this.newAccData         = {
            accountName: '', street: '', city: '', province: '', postalCode: '', country: '',
            industry: '', subIndustry: '',
            salutation: '', firstName: '', lastName: '', contactNumber: '', email: '', designation: '', department: '',
            gstNumber: '', unRegisteredGst: false,
            typeOfCustomer: '',
        };
        this._resetContact();
    }

    // ── Contact picker handlers ───────────────────────────────────────────────

    handleContactSearchChange(evt) {
        this.contactSearchTerm = evt.target.value;
        const term = this.contactSearchTerm;
        clearTimeout(this._contactSearchTimer);

        if (this.searchAllContactsMode) {
            // Global Apex search — debounced, min 2 chars
            if (!term || term.length < 2) {
                this.contactResults = [];
                this.showContactDropdown = false;
                return;
            }
            this._isContactSearching = true;
            this.showContactDropdown = true;
            this._contactSearchTimer = setTimeout(() => {
                searchAllContacts({ searchTerm: term })
                    .then(r => { this.contactResults = r || []; this.showContactDropdown = true; })
                    .catch(() => { this.contactResults = []; })
                    .finally(() => { this._isContactSearching = false; });
            }, SEARCH_DELAY);
            return;
        }

        // Local filter over account-related contacts
        const lc = (term || '').toLowerCase();
        this.contactResults = lc
            ? this._allContacts.filter(c =>
                (c.name  || '').toLowerCase().includes(lc) ||
                (c.email || '').toLowerCase().includes(lc))
            : [...this._allContacts];
        this.showContactDropdown = true;
    }

    handleSearchAllContactsToggle(evt) {
        this.searchAllContactsMode = evt.target.checked;
        this.contactSearchTerm     = '';
        // Reset to related contacts when toggling off
        this.contactResults        = this.searchAllContactsMode ? [] : [...this._allContacts];
    }

    handleContactFocus() {
        this._conFocused         = true;
        if (!this.searchAllContactsMode) {
            this.contactResults      = [...this._allContacts];
            this.showContactDropdown = true;
        } else if (this.contactResults.length > 0) {
            this.showContactDropdown = true;
        }
    }

    handleContactBlur() {
        this._conFocused = false;
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        setTimeout(() => { if (!this._conFocused) this.showContactDropdown = false; }, 200);
    }

    handleSelectContact(evt) {
        const id = evt.currentTarget.dataset.id;
        const c  = (this.contactResults || []).find(x => x.id === id)
                || (this._allContacts   || []).find(x => x.id === id);
        if (!c) return;

        // If picked via global search and the contact lives under a different
        // account than the one selected on this visit, flag it for reparent on save.
        const accId = this._safeId(this.selectedAccount.id, '001');
        this._contactNeedsReparent =
            this.searchAllContactsMode && !!c.accountId && !!accId && c.accountId !== accId;

        this.selectedContact     = c;
        this.contactSearchTerm   = '';
        this.showContactDropdown = false;

        // Snapshot which Contact fields were empty — those stay editable.
        this._conEmptyAtSelect = {
            salutation : !c.salutation,
            firstName  : !c.firstName,
            lastName   : !c.lastName,
            designation: !c.title,
            department : !c.department,
            phone      : !c.phone,
            email      : !c.email,
        };

        this.formData = {
            ...this.formData,
            contactName : c.name       || '',
            salutation  : c.salutation || '',
            firstName   : c.firstName  || '',
            lastName    : c.lastName   || '',
            phone       : c.phone      || '',
            email       : c.email      || '',
            designation : c.title      || '',
            department  : c.department || '',
        };
    }

    clearSelectedContact() { this._resetContact(); }

    _resetContact() {
        this.selectedContact      = {};
        this._conEmptyAtSelect    = { salutation: false, firstName: false, lastName: false, designation: false, department: false, phone: false, email: false };
        this._allContacts         = [];
        this.contactResults       = [];
        this.contactSearchTerm    = '';
        this.showContactDropdown  = false;
        this._contactNeedsReparent = false;
        this.searchAllContactsMode = false;
        this.formData = {
            ...this.formData,
            contactName: '', salutation: '', firstName: '', lastName: '', phone: '', email: '', designation: '', department: '',
        };
    }

    // ── Field handlers ────────────────────────────────────────────────────────

    handleFieldChange(evt) {
        const field = evt.target.fieldName || evt.target.dataset.field;
        // Inline country change → reset dependent state.
        if (field === 'countryCode') {
            this.formData = { ...this.formData, countryCode: evt.target.value, stateCode: '' };
            return;
        }
        this.formData = { ...this.formData, [field]: evt.target.value };
    }

    handleCheckboxChange(evt) {
        const field = evt.target.fieldName || evt.target.dataset.field;
        this.formData = { ...this.formData, [field]: evt.target.checked };
    }

    handleIndustryChange(evt) {
        this.formData = { ...this.formData, industry: evt.detail.value, subIndustry: '' };
        console.log('industryPicklist: ',JSON.stringify(this.industryPicklist));
        
        const controllerValues = this.subIndustryPicklist.data.controllerValues;
        console.log('controllerValues: ', JSON.stringify(controllerValues));
        
        const controllingIndex = controllerValues[evt.detail.value];
        console.log('controllingIndex: ', controllingIndex);

        this.filteredSubIndustries = this.subIndustryPicklist.data.values
            .filter(option => option.validFor.includes(controllingIndex))
            .map(v => ({ label: v.label, value: v.value }));
        console.log('filteredSubIndustries: ', JSON.stringify(this.filteredSubIndustries));
    }

    // GST / Un-Registered mutual exclusion (main form)
    handleGstChange(evt) {
        const val = evt.target.value || '';
        this.formData = {
            ...this.formData,
            gstNumber      : val,
            unRegisteredGst: val.trim() !== '' ? false : this.formData.unRegisteredGst,
        };
    }

    handleUnRegisteredChange(evt) {
        const checked = evt.target.checked;
        this.formData = {
            ...this.formData,
            unRegisteredGst: checked,
            gstNumber      : checked ? '' : this.formData.gstNumber,
        };
    }

    handleModalIndustryChange(evt) {
        this.newAccData = { ...this.newAccData, industry: evt.detail.value, subIndustry: '' };
    }

    // GST / Un-Registered mutual exclusion (modal)
    handleModalGstChange(evt) {
        const val = evt.target.value || '';
        this.newAccData = {
            ...this.newAccData,
            gstNumber      : val,
            unRegisteredGst: val.trim() !== '' ? false : this.newAccData.unRegisteredGst,
        };
    }

    handleModalUnRegisteredChange(evt) {
        const checked = evt.target.checked;
        this.newAccData = {
            ...this.newAccData,
            unRegisteredGst: checked,
            gstNumber      : checked ? '' : this.newAccData.gstNumber,
        };
    }

    handleNewAccChange(evt) {
        const field = evt.target.dataset.field;
        const value = evt.target.value;
        // Country drives state dependency — reset province when country changes.
        if (field === 'country') {
            this.newAccData = { ...this.newAccData, country: value, province: '' };
            return;
        }
        this.newAccData = { ...this.newAccData, [field]: value };
    }

    handleNewAccAddressChange(evt) {
        const { street, city, province, postalCode, country } = evt.detail;
        this.newAccData = { ...this.newAccData, street, city, province, postalCode, country };
    }

    // ── Modal ─────────────────────────────────────────────────────────────────

    handleModalCancel() {
        this.showModal     = false;
        this.duplicateInfo = null;
        this.newAccData    = {
            accountName: '',
            street: '', city: '', province: '', postalCode: '', country: '',
            salutation: '', firstName: '', lastName: '', contactNumber: '', email: '',
            designation: '', department: '',
            gstNumber: '', unRegisteredGst: false,
        };
    }

    handleDismissDuplicate() {
        this.duplicateInfo = null;
    }

    async handleModalSave() {
        const modalInputs = [...this.template.querySelectorAll('.cvf-modal lightning-input')];
        let allValid = true;
        modalInputs.forEach(i => { if (i.required && !i.reportValidity()) allValid = false; });

        const phone = (this.newAccData.contactNumber || '').trim();
        if (phone && !/^[6-9]\d{9}$/.test(phone.replace(/^\+91/, ''))) {
            this.showToast('Validation Error',
                'Enter a valid 10-digit mobile number starting with 6, 7, 8, or 9.', 'error');
            allValid = false;
        }
        if (!allValid) return;

        // ── Duplicate check ───────────────────────────────────────────────────
        this.duplicateInfo = null;
        this.isSaving = true;
        try {
            const dup = await checkDuplicate({ formData: {
                accountName  : this.newAccData.accountName,
                contactName  : [this.newAccData.salutation, this.newAccData.firstName, this.newAccData.lastName].filter(Boolean).join(' '),
                email        : this.newAccData.email,
                contactNumber: this.newAccData.contactNumber,
                gstNumber    : this.newAccData.gstNumber,
            }});
            if (dup && (dup.accountId || dup.contactId)) {
                this.duplicateInfo = dup;
                this.isSaving = false;
                return;
            }
        } catch (e) {
            this.showToast('Error', e.body?.message || 'Duplicate check failed.', 'error');
            this.isSaving = false;
            return;
        } finally {
            this.isSaving = false;
        }

        // ── No duplicate — store new account data locally, no Apex call yet.
        // CV + Temp are created together atomically when the user clicks Save Visit,
        // so the Temp record's Customer_Visit__c is set at insert time and is never
        // locked by the approval automation before we can write the lookup.
        this.selectedAccount = {
            id    : null,             // no Temp record exists yet
            name  : this.newAccData.accountName,
            city  : this.newAccData.city,
            state : this.newAccData.province,
            source: 'NEW_ACCOUNT',
        };

        const newContact = {
            id        : null,
            name      : [this.newAccData.salutation, this.newAccData.firstName, this.newAccData.lastName].filter(Boolean).join(' '),
            phone     : this.newAccData.contactNumber,
            email     : this.newAccData.email,
            title     : this.newAccData.designation,
            department: this.newAccData.department,
        };
        this._allContacts    = [newContact];
        this.contactResults  = [newContact];
        this.selectedContact = newContact;

        this.formData = {
            ...this.formData,
            companyName    : this.newAccData.accountName,
            contactName    : [this.newAccData.salutation, this.newAccData.firstName, this.newAccData.lastName].filter(Boolean).join(' '),
            salutation     : this.newAccData.salutation,
            firstName      : this.newAccData.firstName,
            lastName       : this.newAccData.lastName,
            phone          : newContact.phone || '',
            email          : newContact.email || '',
            designation    : newContact.title       || '',
            department     : newContact.department  || '',
            industry       : this.newAccData.industry    || this.formData.industry,
            subIndustry    : this.newAccData.subIndustry || '',
            gstNumber      : this.newAccData.gstNumber      || '',
            unRegisteredGst: this.newAccData.unRegisteredGst || false,
            typeOfCustomer : this.newAccData.typeOfCustomer || this.formData.typeOfCustomer || '',
        };

        this.showModal = false;
        this.showToast('Account details saved',
            'Fill in the visit details below then click Save Visit.', 'info');
    }

    // ── Save / Update ─────────────────────────────────────────────────────────

    async handleSave() {
        if (!this.hasAccount) {
            this.showToast('No Account Selected',
                'Please search and select a company, or create a new one.', 'warning');
            return;
        }
        if (!this.validateForm()) return;

        this.isSaving = true;
        try {
            // Reparent contact to selected account if it was picked via global search
            // and currently lives under a different account.
            if (this._contactNeedsReparent) {
                const accId = this._safeId(this.selectedAccount.id, '001');
                const conId = this._safeId(this.selectedContact.id, '003');
                if (accId && conId) {
                    await reparentContact({ contactId: conId, newAccountId: accId });
                    this._contactNeedsReparent = false;
                }
            }
            const withCountryCode = (p) => {
                const v = (p || '').trim();
                if (!v) return v;
                return v.startsWith('+') ? v : '+91' + v;
            };
            const visitPayload = {
                contactId      : this._safeId(this.selectedContact.id, '003'),
                companyName    : this.formData.companyName,
                contactName    : [this.formData.salutation, this.formData.firstName, this.formData.lastName].filter(Boolean).join(' '),
                designation    : this.formData.designation,
                typeOfCustomer : this.formData.typeOfCustomer,
                phone          : withCountryCode(this.formData.phone),
                email          : this.formData.email,
                industry       : this.formData.industry,
                subIndustry    : this.formData.subIndustry,
                followUpDate   : this.formData.followUpDate || null,
                demoVisit      : this.formData.demoVisit,
                visitNotes     : this.formData.visitNotes,
                gstNumber      : this.formData.gstNumber      || null,
                unRegisteredGst: this.formData.unRegisteredGst || false,
            };

            if (this.isEditMode) {
                // ── Edit: always uses the real account stored on the record
                const editPayload = {
                    ...visitPayload,
                    recordId  : this.recordId,
                    accountId : this._safeId(this.selectedAccount.id, '001'),
                };
                await updateCustomerVisit({ visitData: editPayload });
                this.showToast('Success', 'Customer Visit updated successfully.', 'success');
                // eslint-disable-next-line @lwc/lwc/no-async-operation
                setTimeout(() => {
                    this[NavigationMixin.Navigate]({
                        type: 'standard__recordPage',
                        attributes: { recordId: this.recordId, actionName: 'view' },
                    });
                }, 1000);

            } else if (this.selectedAccount.source === 'NEW_ACCOUNT') {
                // ── New account path: create CV + Temp atomically so the
                //    Customer_Visit__c lookup is set at Temp insert time,
                //    before the approval automation fires and locks the record.
                // State/Country are picklist-coded → pass ISO codes to Apex
                // (the combobox value is the code; the label is shown to the user).
                const newAccPayload = {
                    accountName      : this.newAccData.accountName,
                    city             : this.newAccData.city,
                    stateCode        : this.newAccData.province,
                    street           : this.newAccData.street,
                    postalCode       : this.newAccData.postalCode,
                    countryCode      : this.newAccData.country,
                    contactName      : [this.newAccData.salutation, this.newAccData.firstName, this.newAccData.lastName].filter(Boolean).join(' '),
                    salutation       : this.newAccData.salutation,
                    firstName        : this.newAccData.firstName,
                    lastName         : this.newAccData.lastName,
                    contactNumber    : withCountryCode(this.newAccData.contactNumber),
                    email            : this.newAccData.email,
                    designation      : this.newAccData.designation,
                    department       : this.newAccData.department,
                    industry         : this.formData.industry,
                    subIndustry      : this.formData.subIndustry,
                    typeOfCustomer   : this.formData.typeOfCustomer,
                    gstNumber        : this.newAccData.gstNumber      || null,
                    unRegisteredGst  : this.newAccData.unRegisteredGst || false,
                    matchedAccountId : null,
                    matchedContactId : null,
                    salesManagerId   : this._salesManagerId,
                };
                const cvId = await saveVisitWithNewAccount({
                    visitData  : visitPayload,
                    newAccData : newAccPayload,
                });
                this.showToast('Success',
                    'Customer Visit saved. New account sent for approval.', 'success');
                this.navigateToRecord(cvId);

            } else if (!this.hasContact && this._safeId(this.selectedAccount.id, '001')) {
                // ── Existing account + new contact → CV + Temp CV for contact approval.
                // Address fields are NOT sent (master Account already has them); the flow
                // only needs the new-contact info to create the Contact under Matched_Account__c.
                const newConPayload = {
                    accountName    : this.selectedAccount.name,
                    industry       : this.formData.industry       || '',
                    subIndustry    : this.formData.subIndustry    || '',
                    typeOfCustomer : this.formData.typeOfCustomer || '',
                    gstNumber      : this.formData.gstNumber      || null,
                    unRegisteredGst: this.formData.unRegisteredGst || false,
                    salutation     : this.formData.salutation,
                    firstName      : this.formData.firstName,
                    lastName       : this.formData.lastName,
                    contactNumber  : withCountryCode(this.formData.phone),
                    email          : this.formData.email,
                    designation    : this.formData.designation,
                    department     : this.formData.department     || null,
                    salesManagerId : this._salesManagerId,
                };
                const savePayload = {
                    ...visitPayload,
                    accountId : this._safeId(this.selectedAccount.id, '001'),
                };
                const cvId = await saveVisitWithNewContact({
                    visitData   : savePayload,
                    contactData : newConPayload,
                });
                this.showToast('Success',
                    'Customer Visit saved. New contact sent for approval.', 'success');
                this.navigateToRecord(cvId);

            } else if (this.hasDirtyDelta) {
                // ── Existing acc + existing contact, but user filled in fields
                //    that were empty on the master records → Temp CV + approval.
                //    Approver applies the deltas back to the existing Account / Contact.
                const deltaPayload = {
                    accountName    : this.selectedAccount.name,
                    street         : this.formData.street         || '',
                    city           : this.formData.city           || '',
                    stateCode      : this.formData.stateCode      || '',
                    postalCode     : this.formData.postalCode     || '',
                    countryCode    : this.formData.countryCode    || '',
                    industry       : this.formData.industry       || '',
                    subIndustry    : this.formData.subIndustry    || '',
                    typeOfCustomer : this.formData.typeOfCustomer || '',
                    gstNumber      : this.formData.gstNumber      || null,
                    unRegisteredGst: this.formData.unRegisteredGst || false,
                    salutation     : this.formData.salutation     || '',
                    firstName      : this.formData.firstName      || '',
                    lastName       : this.formData.lastName       || '',
                    contactNumber  : withCountryCode(this.formData.phone),
                    email          : this.formData.email          || '',
                    designation    : this.formData.designation    || '',
                    department     : this.formData.department     || '',
                    salesManagerId : this._salesManagerId,
                };
                const savePayload = {
                    ...visitPayload,
                    accountId : this._safeId(this.selectedAccount.id, '001'),
                };
                const cvId = await saveVisitWithExistingDelta({
                    visitData : savePayload,
                    deltaData : deltaPayload,
                });
                this.showToast('Success',
                    'Customer Visit saved. Updates to existing record sent for approval.', 'success');
                this.navigateToRecord(cvId);

            } else {
                // ── Existing account + existing contact, no changes to master → direct CV save.
                const savePayload = {
                    ...visitPayload,
                    accountId : this._safeId(this.selectedAccount.id, '001'),
                };
                const cvId = await saveCustomerVisit({ visitData: savePayload });
                this.showToast('Success', 'Customer Visit saved.', 'success');
                this.navigateToRecord(cvId);
            }

        } catch (e) {
            this.showToast('Error', e.body?.message || 'Operation failed.', 'error');
        } finally {
            this.isSaving = false;
        }
    }

    // Returns ID only if it starts with the expected prefix, else null
    _safeId(idVal, prefix) {
        if (!idVal) return null;
        return String(idVal).startsWith(prefix) ? idVal : null;
    }

    // ── Validation ────────────────────────────────────────────────────────────

    validateForm() {
        const inputs = [
            ...this.template.querySelectorAll('lightning-input'),
            ...this.template.querySelectorAll('lightning-combobox'),
            ...this.template.querySelectorAll('lightning-textarea'),
        ];
        let allValid = true;
        inputs.forEach(i => { if (i.required && !i.reportValidity()) allValid = false; });

        const phone = (this.formData.phone || '').trim();
        if (phone && !/^[6-9]\d{9}$/.test(phone.replace(/^\+91/, ''))) {
            this.showToast('Validation Error',
                'Enter a valid 10-digit mobile number starting with 6, 7, 8, or 9.', 'error');
            allValid = false;
        }
        if (!allValid) {
            this.showToast('Validation Error', 'Please fill in all required fields.', 'error');
        }
        return allValid;
    }

    // ── Navigation ────────────────────────────────────────────────────────────

    handleCancel() {
        if (this.isEditMode) {
            this[NavigationMixin.Navigate]({
                type: 'standard__recordPage',
                attributes: { recordId: this.recordId, actionName: 'view' },
            });
        } else {
            this[NavigationMixin.Navigate]({
                type: 'standard__objectPage',
                attributes: { objectApiName: 'Customer_Visit__c', actionName: 'list' },
            });
        }
    }

    navigateToRecord(recordId) {
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        setTimeout(() => {
            this[NavigationMixin.Navigate]({
                type: 'standard__recordPage',
                attributes: { recordId, actionName: 'view' },
            });
        }, 1500);
    }

    // ── Toast ─────────────────────────────────────────────────────────────────

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}