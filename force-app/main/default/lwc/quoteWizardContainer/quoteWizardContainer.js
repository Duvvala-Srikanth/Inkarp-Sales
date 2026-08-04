import { LightningElement, api, track, wire } from 'lwc';
import { getRecord, getFieldValue } from 'lightning/uiRecordApi';
import finishV2 from '@salesforce/apex/QuoteProductController.finishV2';
import getExistingQuoteData from '@salesforce/apex/QuoteProductController.getExistingQuoteData';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

import { NavigationMixin } from 'lightning/navigation';
const QUOTE_OPP_FIELD = 'Quote.OpportunityId';
const OPPORTUNITY_PLACE_OF_SUPPLY_FIELD = 'Opportunity.Place_of_Supply__c';

export default class QuoteWizardContainer extends NavigationMixin(LightningElement) {
    @api recordId; // OpportunityId OR QuoteId — determined by @wire below

    @track step = 'select';
    @track pricebookId;
    @track items = [];
    @track preselectedItems = [];
    @track existingCustomLP = false;
    @track existingPaymentTerms = '100% Advance';
    @track existingFocItems = [];
    @track existingOptionalRows = [];
    @track isLoadingExisting = false;
    @track isReady = false;
    @track existingQuotationType = null;
    @track existingQuotationTerms = null;
    @track existingIqOq = null;
    @track existingPq = null;
    @track _opportunityId = null;
    @track _quoteId = null;
    @track existingPoNumber = null;
    @track existingPoValue = null;
    @track existingDeliveryTerms = null;
    @track existingWarrantyTerms = null;
    @track existingAmc = null;
    @track existingEnterNoOfYears = null;
    @track existingPoDate = null;
    @track existingPlaceOfSupply = null;
    @track existingQuoteSubject = null;
    @track existingQuoteFileName = null;

    @api
    resetSaving() {
        this.isSaving = false;
    }

    get opportunityIdForChild() {
        return this._opportunityId;
    }

    get quoteIdForChild() {
        return this._quoteId;
    }

    get isStepSelect() { return this.step === 'select'; }
    get isStepReview()  { return this.step === 'review'; }

    @wire(getRecord, { recordId: '$recordId', fields: [QUOTE_OPP_FIELD, OPPORTUNITY_PLACE_OF_SUPPLY_FIELD] })
    wiredRecord({ data, error }) {
        if (!this.recordId) {
            return;
        }

        if (error) {
            const prefix = String(this.recordId).substring(0, 3);
            if (prefix === '0Q0') {
                // Quote — cannot safely fall through to "new quote" mode
                this._quoteId = this.recordId;
                this._opportunityId = null;
                this.isReady = false;
            } else {
                this._quoteId = null;
                this._opportunityId = this.recordId;
                this.existingPlaceOfSupply = null;
                this.isReady = true;
            }
            return;
        }

        if (!data) return;

        // Use the record's actual apiName instead of sniffing a field that can be
        // momentarily null on early/cached LDS callbacks for a Quote — that race
        // was causing edit-mode opens to be misclassified as "new quote" with the
        // QuoteId passed in as opportunityId, producing an empty product grid until refresh.
        const apiName = data.apiName;
        const prefix = String(this.recordId).substring(0, 3);
        const isQuote = apiName === 'Quote' || (!apiName && prefix === '0Q0');
        const isOpportunity = apiName === 'Opportunity' || (!apiName && prefix === '006');

        if (isQuote) {
            const oppId = getFieldValue(data, QUOTE_OPP_FIELD);
            if (!oppId) {
                // Partial / pre-hydrated payload — wait for the next callback.
                return;
            }
            this._quoteId = this.recordId;
            this._opportunityId = oppId;
            this.loadExistingQuoteData();
        } else if (isOpportunity) {
            this._quoteId = null;
            this._opportunityId = this.recordId;
            this.existingPlaceOfSupply = getFieldValue(data, OPPORTUNITY_PLACE_OF_SUPPLY_FIELD) || null;
            this.isReady = true;
        }
    }

    async loadExistingQuoteData() {
        this.isLoadingExisting = true;
        try {
            const data = await getExistingQuoteData({ quoteId: this._quoteId });
            console.log('Existing quote data:', JSON.stringify(data));
            this.pricebookId = data.pricebookId;
            this.existingCustomLP = data.customLP || false;
            this.existingPaymentTerms = data.paymentTerms || '100% Advance';
            this.existingQuotationType = data.quotationType || null;
            this.existingQuotationTerms = data.quotationTerms || null;
            this.existingIqOq = data.iqOq || null;
            this.existingPq = data.pq || null;
            this.existingPoNumber = data.poNumber || null;
            this.existingPoValue = data.poValue || null;
            this.existingDeliveryTerms = data.deliveryTerms || null;
            this.existingWarrantyTerms = data.warrantyTerms || undefined;
            this.existingAmc = data.amc || null;
            this.existingEnterNoOfYears = data.enterNoOfYears || null;
            this.existingAdditionalAmcAfterWarranty = data.additionalAmcAfterWarranty || null;
            this.existingPoDate = data.poDate || null;
            this.existingPlaceOfSupply = data.placeOfSupply || null;
            this.existingQuoteSubject = data.quoteSubject || null;
            this.existingQuoteFileName = data.existingQuoteFileName || null;

            // ── FIX: carry productName, productCode AND vendorPrincipalName
            // so handleNext in the selector has them as fallback when a product
            // is preselected but doesn't appear in the current search page.
            this.preselectedItems = (data.items || []).map(i => ({
                pricebookEntryId: i.pricebookEntryId,
                quantity: i.quantity,
                unitPrice: i.unitPrice,
                discount: (i.discount !== null && i.discount !== undefined) ? i.discount : null,
                listPrice: i.listPrice,
                customListPrice: i.customListPrice || null,
                productName: i.productName || null,
                productCode: i.productCode || null,
                vendorPrincipalName: i.vendorPrincipalName || null,
                maxDiscountAllowed: i.maxDiscountAllowed ?? null,
                approvalComments: i.approvalComments || null
            }));

            if (data.focItems && data.focItems.length) {
                this.existingFocItems = data.focItems.map(f => ({
                    existingFocId: f.existingFocId || null,
                    inkarpFOC: f.inkarpFOC || false,
                    productId: f.productId || null,
                    productName: f.productName || null,
                    productCode: f.productCode || null,
                    brand: f.brand || null,
                    description: f.description || null,
                    quantity: f.quantity || 1,
                    valueInclGst: f.valueInclGst || 0,
                    // Pricing fields for Inkarp FOC
                    focListPrice: f.focListPrice ?? null,
                    focDiscount: f.focDiscount ?? null,
                    focUnitSalesPrice: f.focUnitSalesPrice ?? null,
                    // File placeholders (edit doesn't preload files)
                    fileName: null,
                    fileBase64: null,
                    includeInQuote: f.includeInQuote !== false,
                    thirdPartyProductName: f.thirdPartyProductName || ''
                }));
            }

            if (data.optionalJson) {
                try {
                    const parsed = JSON.parse(data.optionalJson);
                    this.existingOptionalRows = parsed.map(r => ({
                        id: r.pricebookEntryId || null,
                        name: r.productName || null,
                        code: r.productCode || null,
                        unitPrice: r.unitPrice || null,
                        quantity: r.quantity || 1,
                        includeInQuote: r.includeInQuote !== false
                    }));
                } catch(e) {}
            }
        } catch (e) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Failed to load existing quote',
                message: e?.body?.message || e?.message,
                variant: 'error'
            }));
        } finally {
            this.isLoadingExisting = false;
            this.isReady = true;
        }
    }

    handleNext(event) {
        const detail = event.detail || {};
        this.pricebookId = detail.pricebookId;
        this.items = detail.items || [];
        this.preselectedItems = detail.items || [];
        this.step = 'review';
    }

    handleBack() {
        this.step = 'select';
    }

    handleCancel() {
        if (this._quoteId) {
            this[NavigationMixin.Navigate]({
                type: 'standard__recordPage',
                attributes: { recordId: this._quoteId, actionName: 'view' }
            });
        } else {
            this[NavigationMixin.Navigate]({
                type: 'standard__recordPage',
                attributes: { recordId: this._opportunityId, actionName: 'view' }
            });
        }
        this.dispatchEvent(new CustomEvent('close'));
    }

    async handleFinish(event) {
        const detail = event.detail || {};
        const customLP = detail.customLP === true;
        const payloadItems = detail.items;

        if (!this._opportunityId || !this.pricebookId || !Array.isArray(payloadItems) || payloadItems.length === 0) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'No products selected',
                message: 'Please select at least one product before finishing.',
                variant: 'error'
            }));
            try {
                const reviewComp = this.template.querySelector('c-quote-product-review');
                if (reviewComp && typeof reviewComp.resetSaving === 'function') {
                    reviewComp.resetSaving();
                }
            } catch (ignore) {}
            return;
        }

        try {
            const result = await finishV2({ finishV2: JSON.stringify({
                opportunityId: this._opportunityId,
                pricebookId: this.pricebookId,
                quoteId: this._quoteId || null,
                selections: payloadItems,
                customLP: customLP,
                focItems: detail.focItems || [],
                optionalItems: detail.optionalItems || [],
                paymentTerms: detail.paymentTerms || '100% Advance',
                quotationType: detail.quotationType || null,
                quotationTerms: detail.quotationTerms || null,
                iqOq: detail.iqOq || null,
                pq: detail.pq || null,
                quoteFileName: detail.quoteFileName || null,
                quoteFileBase64: detail.quoteFileBase64 || null,
                deliveryTerms: detail.deliveryTerms || null,
                warrantyTerms: detail.warrantyTerms || null,
                amc: detail.amc || null,
                poNumber: detail.poNumber || null,
                poValue: detail.poValue ?? null,
                poDate: detail.poDate || null,
                quoteSubject: detail.quoteSubject || null,

                // New controlling picklists
                additionalAmcAfterWarranty: detail.additionalAmcAfterWarranty || null,
                transportationCharges: detail.transportationCharges || null,
                additionalWarrantyTerms: detail.additionalWarrantyTerms || null,

                // Include in Quote flags
                includeIqoq: detail.includeIqoq === true,
                includePq: detail.includePq === true,
                includeAmc: detail.includeAmc === true,
                includeTransportation: detail.includeTransportation === true,
                includeAdditionalWarranty: detail.includeAdditionalWarranty === true,

                // Placeholder-driven values
                enterIqoqValue: detail.enterIqoqValue || null,
                enterPqValue: detail.enterPqValue || null,
                enterAmcValue: detail.enterAmcValue || null,
                enterAmcValue2: detail.enterAmcValue2 || null,
                transChargesValue: detail.transChargesValue || null,
                addlWarrantyTermsValue: detail.addlWarrantyTermsValue || null,
                enterNoOfYears: detail.enterNoOfYears || null,
                placeOfSupply: detail.placeOfSupply || null
            })});

            const resultQuoteId = result?.quoteId;
            const qliCount = (result?.quoteLineItemIds || []).length;
            const oliCount = (result?.opportunityLineItemIds || []).length;
            const focCount = (result?.focRecordIds || []).length;
            const isEditMode = !!this._quoteId;

            if ((qliCount + oliCount + focCount) === 0) {
                if (result && result.message) {
                    this.dispatchEvent(new ShowToastEvent({
                        title: 'Details',
                        message: result.message,
                        variant: 'error',
                        mode: 'sticky'
                    }));
                }
                return;
            }

            this.dispatchEvent(new ShowToastEvent({
                title: isEditMode ? 'Quote Updated' : 'Quote Created',
                message: isEditMode
                    ? `Quote updated successfully with ${qliCount} line item(s).`
                    : `Quote created with ${qliCount} QLI(s), ${oliCount} OLI(s), ${focCount} FOC item(s).`,
                variant: 'success'
            }));

            if (result && result.message) {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Details',
                    message: result.message,
                    variant: 'warning',
                    mode: 'sticky'
                }));
            }

            this.dispatchEvent(new CustomEvent('close'));

            if (isEditMode) {
                // eslint-disable-next-line @lwc/lwc/no-async-operation
                setTimeout(() => {
                    window.location.assign('/lightning/r/Quote/' + (this._quoteId || resultQuoteId) + '/view');
                }, 500);
            } else if (resultQuoteId) {
                // eslint-disable-next-line @lwc/lwc/no-async-operation
                setTimeout(() => {
                    window.location.assign('/lightning/r/Quote/' + resultQuoteId + '/view');
                }, 500);
            }

        } catch (e) {
            try {
                const reviewComp = this.template.querySelector('c-quote-product-review');
                if (reviewComp && typeof reviewComp.resetSaving === 'function') {
                    reviewComp.resetSaving();
                }
            } catch (ignore) {}
            console.error(e);
            const msg = e?.body?.message || e?.message || 'Save failed';
            this.dispatchEvent(new ShowToastEvent({
                title: 'Save Failed',
                message: msg,
                variant: 'error',
                mode: 'sticky'
            }));
        }
    }

    get isEditMode() {
        return !!this._quoteId;
    }

    get step1Class() {
        return this.isStepSelect ? 'ink-step ink-step--active' : 'ink-step ink-step--done';
    }

    get step2Class() {
        return this.isStepReview ? 'ink-step ink-step--active' : 'ink-step';
    }
}