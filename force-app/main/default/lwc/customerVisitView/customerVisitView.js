// customerVisitView.js
import { LightningElement, api, track, wire } from 'lwc';
import { NavigationMixin }                     from 'lightning/navigation';
import { ShowToastEvent }                      from 'lightning/platformShowToastEvent';
import { CurrentPageReference }                from 'lightning/navigation';

import getVisitRecord  from '@salesforce/apex/CustomerVisitFormController.getVisitRecord';
import getTempForVisit from '@salesforce/apex/CustomerVisitFormController.getTempForVisit';

export default class CustomerVisitView extends NavigationMixin(LightningElement) {

    @api recordId;

    @track record    = {};
    @track tempRecord = null;
    @track isLoading = true;
    @track error     = null;

    // ── Wire page ref in case recordId comes from URL ─────────────────────────
    @wire(CurrentPageReference)
    pageRef(ref) {
        if (ref?.attributes?.recordId && !this.recordId) {
            this.recordId = ref.attributes.recordId;
        }
    }

    connectedCallback() {
        if (this.recordId) this._load();
    }

    _load() {
        this.isLoading = true;
        this.error     = null;
        Promise.all([
            getVisitRecord({ recordId: this.recordId }),
            getTempForVisit({ cvId: this.recordId })
        ])
            .then(([rec, temp]) => {
                this.record     = rec;
                this.tempRecord = temp;
            })
            .catch(e  => { this.error  = e.body?.message || 'Failed to load record.'; })
            .finally(() => { this.isLoading = false; });
    }

    // ── Computed display values ───────────────────────────────────────────────

    get accountName()  { return this.record.Account__r?.Name   || this.record.Company_Name__c  || '—'; }
    get contactName()  { return this.record.Contact__r?.Name   || this.record.Contact_Person__c || '—'; }
    get companyName()  { return this.record.Company_Name__c    || '—'; }

    get salutation() { return this.tempRecord?.Salutation__c || this.record.Contact__r?.Salutation || '—'; }
    get firstName()  { return this.tempRecord?.First_Name__c || this.record.Contact__r?.FirstName  || '—'; }
    get lastName()   { return this.tempRecord?.Last_Name__c  || this.record.Contact__r?.LastName   || '—'; }

    get designation()  { return this.record.Designation__c                                           || '—'; }
    get department()   { return this.tempRecord?.Department__c || this.record.Contact__r?.Department || '—'; }
    get phone()        { return this.record.Phone__c           || '—'; }
    get email()        { return this.record.Email__c           || '—'; }
    get industry()     { return this.record.Industry__c        || '—'; }
    get subIndustry()  { return this.record.Sub_Industry__c    || '—'; }
    get typeOfCustomer() { return this.record.Type_of_Customer__c || this.record.Account__r?.Account_Type__c || '—'; }

    // Compound AddressNew__c returns an object with both label and code subfields:
    // { street, city, state, stateCode, country, countryCode, postalCode }.
    // Prefer labels (state/country) for display; fall back to the resolved code subfields.
    get _addr()      { return this.tempRecord?.AddressNew__c || {}; }
    get street()     { return this._addr.street     || this.tempRecord?.AddressNew__Street__s      || this.record.Account__r?.BillingStreet     || '—'; }
    get city()       { return this._addr.city       || this.tempRecord?.AddressNew__City__s        || this.record.Account__r?.BillingCity       || '—'; }
    get state()      { return this._addr.state      || this.tempRecord?.AddressNew__StateCode__s   || this.record.Account__r?.BillingState      || '—'; }
    get pinCode()    { return this._addr.postalCode || this.tempRecord?.AddressNew__PostalCode__s  || this.record.Account__r?.BillingPostalCode || '—'; }
    get country()    { return this._addr.country    || this.tempRecord?.AddressNew__CountryCode__s || this.record.Account__r?.BillingCountry    || '—'; }
    get gstNumber()    { return this.record.Unregistered__c
                               ? 'Unregistered'
                               : (this.record.GST_Number__c    || '—'); }
    get unregistered() { return this.record.Unregistered__c    || false; }
    get nextFollowUp() { return this._formatDate(this.record.Follow_Up_Date__c); }
    get demoVisit()    { return this.record.Demo__c            || false; }
    get visitNotes()   { return this.record.Visit_Notes__c     || '—'; }

    get demoVisitLabel() { return this.demoVisit ? 'Yes' : 'No'; }

    get gstClass() {
        return this.unregistered
            ? 'cvv-value cvv-badge cvv-badge--warn'
            : 'cvv-value';
    }

    get hasError() { return !!this.error; }

    _formatDate(val) {
        if (!val) return '—';
        const d = new Date(val);
        return d.toLocaleDateString('en-IN', {
            day: '2-digit', month: 'short', year: 'numeric'
        });
    }

    // ── Navigate to edit ──────────────────────────────────────────────────────
    handleEdit() {
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId  : this.recordId,
                actionName: 'edit',
            },
        });
    }

    // ── Refresh ───────────────────────────────────────────────────────────────
    handleRefresh() { this._load(); }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}