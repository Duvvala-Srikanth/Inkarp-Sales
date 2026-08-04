import { LightningElement, api, track, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getVendorAndListPrice from '@salesforce/apex/QuoteProductController.getVendorAndListPrice';
import { getRecord, getFieldValue } from 'lightning/uiRecordApi';

const OPPORTUNITY_PLACE_OF_SUPPLY_FIELD = 'Opportunity.Place_of_Supply__c';
const OPPORTUNITY_CURRENCY_FIELD = 'Opportunity.CurrencyIsoCode';

export default class QuoteProductReview extends LightningElement {
    @track isSaving = false;

    /**
     * Public API for parent to clear the local "Saving..." overlay
     * when parent-side validation or server errors occur.
     */
    @api
    resetSaving() {
        this.isSaving = false;
    }
    @api opportunityId;
    @api pricebookId;
    @api quoteId;
    @track customLP = false;
    @track rows = [];
    @track focItems = [];
    @track showFocModal = false;
    @track quotationType = null;
    @track iqOq = null;
    @track pq = null;
    @track additionalAmcAfterWarranty = null;
    @track transportationCharges = null;
    @track additionalWarrantyTerms = null;
    @track quotationTerms = null;
    @track placeOfSupply = null;
    @track poNumber = null;
    @track poValue = null;
    @track poDate = null;
    @track currencyCode = 'INR';
    @track quoteStatus = null;
    @track subtotal = null;
    @track totalPriceValue = null;
    @track discountValue = null;
    @track igstValue = null;
    @track sgstValue = null;
    @track cgstValue = null;
    @track grandTotal = null;

    // Include in Quote toggles
    @track includeIqoq = false;
    @track includePq = false;
    @track includeAmc = false;
    @track includeTransportation = false;
    @track includeAdditionalWarranty = false;

    @track showOptionalModal = false;
    @track optionalRows = [];

    // Disclaimer modal for IQ/OQ or PQ when set to "Chargeable Extra"
    @track showDisclaimer = false;
    @track showCreateSaveDisclaimer = false;
    @track showPresentedSaveDisclaimer = false;
    @track hasAcknowledgedPresentedSaveDisclaimer = false;
    pendingFinishPayload = null;

    // Tracked values for placeholder-driven inputs
    @track enterIqoqValue = null;
    @track enterPqValue = null;
    @track enterAmcValue = null;
    @track transChargesValue = null;
    @track addlWarrantyTermsValue = null;
    @track enterAmcValue2 = null;
    @track enterNoOfYears = null;
    @api initialQuotationType = null;
    @api initialQuotationTerms = null;
    @api initialIqOq = null;
    @api initialPq = null;
    @api initialCustomLP     = false;
    @api initialPaymentTerms = '100% Advance';
    @api initialFocItems     = [];
    @api initialOptionalRows = [];
    @track _paymentTermsChangedByUser = false;
    @api initialDeliveryTerms = null;
    @api initialWarrantyTerms = undefined;
    @api initialAmc = null;
    @api initialAdditionalAmcAfterWarranty = null;
    @api initialQuoteSubject = null;
    @api initialPoDate = null;
    @api initialPoNumber = null;
    @api initialPoValue = null;
    @api initialPlaceOfSupply = null;
    @track deliveryTerms = null;
    @track warrantyTerms = null;
    @track amc = null;
    @track quoteSubject = null;
    @api initialQuoteFileName = null;
    DEFAULT_PAYMENT_TERMS = '100% Advance';
    @track paymentTerms = this.DEFAULT_PAYMENT_TERMS;
    optionalColumns = [
        { label: 'Product Name', fieldName: 'name', type: 'text' },
        { label: 'Product Code', fieldName: 'code', type: 'text' },
        { label: 'Unit Price', fieldName: 'unitPrice', type: 'number', cellAttributes: { alignment: 'right' } },
        { label: 'Quantity', fieldName: 'quantity', type: 'number', cellAttributes: { alignment: 'right' } }
    ];

    focForm = {
        inkarpFOC: false,
        productId: null,
        productName: '',
        brand: '',
        description: '',
        quantity: 1,
        valueInclGst: null,       // total = unitSalesPrice * qty
        focUnitPrice: null,       // Unit List Price (LP)
        focDiscount: null,        // % user-entered (no default)
        focUnitSalesPrice: null,  // defaults to LP after product select
        fileName: null,
        fileBase64: null,
        includeInQuote: true,
        thirdPartyProductName: ''
    };

    onFocFileChange = (e) => {
        const file = e.target.files[0];
        if (!file) return;
        const reader = new FileReader();
        reader.onload = () => {
            this.focForm = {
                ...this.focForm,
                fileBase64: reader.result.split(',')[1],
                fileName: file.name
            };
        };
        reader.readAsDataURL(file);
    }

    onFocProductName = (e) => {
        this.focForm = { ...this.focForm, thirdPartyProductName: e.target.value };
    }

    _items = [];

    @api
    get items() {
        return this._items;
    }
    set items(val) {
        this._items = val || [];
        this.rows = this._items.map(i => {
            const standardLP = (i.listPrice !== undefined && i.listPrice !== null)
                ? i.listPrice : (i.unitPrice || null);
            const customLP = (i.customListPrice !== undefined && i.customListPrice !== null)
                ? i.customListPrice : null;

            const displayLP = this.customLP
                ? (customLP !== null ? customLP : standardLP)
                : standardLP;

            const qtyInit = Number(i.quantity || 1);
            const unitInit = Number(i.unitPrice ?? 0);
            const totalInit = Number.isFinite(qtyInit * unitInit) ? parseFloat((qtyInit * unitInit).toFixed(2)) : 0;

            return {
                pricebookEntryId: i.pricebookEntryId,
                quantity: qtyInit,
                originalQuantity: qtyInit,
                selected: true,
                discount: (i.discount !== null && i.discount !== undefined) ? i.discount : null,
                unitPrice: (i.unitPrice ?? null),
                listPrice: displayLP,
                baselineListPrice: standardLP,
                editedListPrice: customLP,
                listPriceError: null,
                unitPriceError: null,
                isFOC: i.isFOC || false,
                isOptional: i.isOptional || false,
                productName: i.productName || '',
                productCode: i.productCode || null,
                vendorPrincipalName: i.vendorPrincipalName || '-',
                totalPrice: totalInit,
                maxDiscountAllowed: (i.maxDiscountAllowed != null) ? Number(i.maxDiscountAllowed) : null
            };
        });
    }

    connectedCallback() {
        if (this.initialCustomLP) {
            this.customLP = this.initialCustomLP;
            this.rows = this.rows.map(r => ({
                ...r,
                listPrice: this.customLP
                    ? (r.editedListPrice !== null && r.editedListPrice !== undefined
                        ? r.editedListPrice
                        : r.baselineListPrice)
                    : r.baselineListPrice
            }));
        }
        if (this.initialPaymentTerms && this.initialPaymentTerms !== '100% Advance') {
            this.paymentTerms = this.initialPaymentTerms;
            this._paymentTermsChangedByUser = false;
        }
        if (this.initialQuotationType) this.quotationType = this.initialQuotationType;
        if (this.initialQuotationTerms) this.quotationTerms = this.initialQuotationTerms;
        if (this.initialIqOq) this.iqOq = this.initialIqOq;
        if (this.initialPq) this.pq = this.initialPq;
        if (this.initialDeliveryTerms) this.deliveryTerms = this.initialDeliveryTerms;
        if (this.initialWarrantyTerms) this.warrantyTerms = this.initialWarrantyTerms;
        if (this.initialAdditionalAmcAfterWarranty) this.additionalAmcAfterWarranty = this.initialAdditionalAmcAfterWarranty;
        if (this.initialAmc) {
            this.amc = this.initialAmc;
            this.enterAmcValue = this.initialAmc;
        }
        if (this.initialQuoteSubject) this.quoteSubject = this.initialQuoteSubject;
        if (this.initialPlaceOfSupply !== undefined && this.initialPlaceOfSupply !== null && this.initialPlaceOfSupply !== '') {
            this.placeOfSupply = this.initialPlaceOfSupply;
        }
        if (this.initialPoNumber) this.poNumber = this.initialPoNumber;
        if (this.initialPoValue !== undefined && this.initialPoValue !== null && this.initialPoValue !== '') this.poValue = this.initialPoValue;
        if (this.initialPoDate) this.poDate = this.initialPoDate;
        if (this.enterNoOfYears === null && this.initialEnterNoOfYears !== undefined) this.enterNoOfYears = this.initialEnterNoOfYears;
        if (this.initialQuoteFileName) this.quoteFileName = this.initialQuoteFileName;
        if (Array.isArray(this.initialFocItems) && this.initialFocItems.length) {
            this.focItems = [...this.initialFocItems];
        }
        if (Array.isArray(this.initialOptionalRows) && this.initialOptionalRows.length) {
            this.optionalRows = [...this.initialOptionalRows];
        }
    }

    @wire(getRecord, { recordId: '$quoteId', fields: [
        'Quote.IQ_OQ__c',
        'Quote.PQ__c',
        'Quote.Additional_AMC_After_Warranty_Period__c',
        'Quote.Transportation_Charges__c',
        'Quote.Additional_Warranty_Terms__c',
        'Quote.Quotation_Terms__c',
        'Quote.Place_of_Supply__c',
        'Quote.Enter_ValueIQOQ__c',
        'Quote.Enter_ValuePQ__c',
        'Quote.Enter_ValueAMC__c',
        'Quote.Transportation_Charges_Value__c',
        'Quote.Additional_Warranty_Terms_Value__c',
        'Quote.Enter_No_of_Years__c',
        'Quote.AMC__c',
        'Quote.Po_Number__c',
        'Quote.Po_Value__c',
        'Quote.PO_Date__c',
        'Quote.Status',
        'Quote.Subtotal',
        'Quote.TotalPrice',
        'Quote.Discount',
        'Quote.IGST__c',
        'Quote.SGST__c',
        'Quote.CGST__c',
        'Quote.Grand_Total__c',
        // Include in Quote flags (seed on edit so values persist if user doesn't toggle)
        'Quote.Include_in_Quote_IQ_OQ__c',
        'Quote.Include_in_Quote_PQ__c',
        'Quote.Include_in_Quote_AMC__c',
        'Quote.Include_in_Quote_Transportation_Charges__c',
        'Quote.Include_in_Quote_Additional_Warranty__c'
    ] })
    wiredQuote({ data }) {
        if (data) {
            try {
                this.iqOq = data.fields?.IQ_OQ__c?.value ?? this.iqOq;
                this.pq = data.fields?.PQ__c?.value ?? this.pq;
                this.additionalAmcAfterWarranty = data.fields?.Additional_AMC_After_Warranty_Period__c?.value ?? this.additionalAmcAfterWarranty;
                this.transportationCharges = data.fields?.Transportation_Charges__c?.value ?? this.transportationCharges;
                this.additionalWarrantyTerms = data.fields?.Additional_Warranty_Terms__c?.value ?? this.additionalWarrantyTerms;
                this.quotationTerms = data.fields?.Quotation_Terms__c?.value ?? this.quotationTerms;
                this.placeOfSupply = data.fields?.Place_of_Supply__c?.value ?? this.placeOfSupply;
                this.poNumber = data.fields?.Po_Number__c?.value ?? this.poNumber;
                this.poValue = data.fields?.Po_Value__c?.value ?? this.poValue;
                this.poDate = data.fields?.PO_Date__c?.value ?? this.poDate;
                this.quoteStatus = data.fields?.Status?.value ?? this.quoteStatus;
                this.subtotal = data.fields?.Subtotal?.value ?? this.subtotal;
                this.totalPriceValue = data.fields?.TotalPrice?.value ?? this.totalPriceValue;
                this.discountValue = data.fields?.Discount?.value ?? this.discountValue;
                this.igstValue = data.fields?.IGST__c?.value ?? this.igstValue;
                this.sgstValue = data.fields?.SGST__c?.value ?? this.sgstValue;
                this.cgstValue = data.fields?.CGST__c?.value ?? this.cgstValue;
                this.grandTotal = data.fields?.Grand_Total__c?.value ?? this.grandTotal;
                // Seed placeholder inputs when editing existing quote
                this.enterIqoqValue = (data.fields?.Enter_ValueIQOQ__c?.value !== undefined) ? data.fields.Enter_ValueIQOQ__c.value : this.enterIqoqValue;
                this.enterPqValue = (data.fields?.Enter_ValuePQ__c?.value !== undefined) ? data.fields.Enter_ValuePQ__c.value : this.enterPqValue;
                // For AMC: Enter No of Months comes from AMC__c, Enter Value comes from Enter_ValueAMC__c
                this.enterAmcValue = (data.fields?.AMC__c?.value !== undefined) ? data.fields.AMC__c.value : this.enterAmcValue;
                this.enterAmcValue2 = (data.fields?.Enter_ValueAMC__c?.value !== undefined) ? data.fields.Enter_ValueAMC__c.value : this.enterAmcValue2;
                // Keep AMC field in sync with "Enter No of Months" for create/edit persistence
                this.amc = this.enterAmcValue ?? this.amc;
                this.transChargesValue = (data.fields?.Transportation_Charges_Value__c?.value !== undefined) ? data.fields.Transportation_Charges_Value__c.value : this.transChargesValue;
                this.addlWarrantyTermsValue = (data.fields?.Additional_Warranty_Terms_Value__c?.value !== undefined) ? data.fields.Additional_Warranty_Terms_Value__c.value : this.addlWarrantyTermsValue;
                this.enterNoOfYears = (data.fields?.Enter_No_of_Years__c?.value !== undefined) ? data.fields.Enter_No_of_Years__c.value : this.enterNoOfYears;
                // Seed Include in Quote booleans on edit so they persist even if not toggled
                this.includeIqoq = (data.fields?.Include_in_Quote_IQ_OQ__c?.value === true);
                this.includePq = (data.fields?.Include_in_Quote_PQ__c?.value === true);
                this.includeAmc = (data.fields?.Include_in_Quote_AMC__c?.value === true);
                this.includeTransportation = (data.fields?.Include_in_Quote_Transportation_Charges__c?.value === true);
                this.includeAdditionalWarranty = (data.fields?.Include_in_Quote_Additional_Warranty__c?.value === true);
            } catch (e) {
                // ignore initial value population errors
            }
        }
    }

    @wire(getRecord, { recordId: '$opportunityId', fields: [OPPORTUNITY_PLACE_OF_SUPPLY_FIELD, OPPORTUNITY_CURRENCY_FIELD] })
    wiredOpportunity({ data }) {
        if (data) {
            const oppCurrency = getFieldValue(data, OPPORTUNITY_CURRENCY_FIELD);
            if (oppCurrency) this.currencyCode = oppCurrency;
            if (!this.quoteId) {
                const opportunityPlaceOfSupply = getFieldValue(data, OPPORTUNITY_PLACE_OF_SUPPLY_FIELD);
                if (opportunityPlaceOfSupply) this.placeOfSupply = opportunityPlaceOfSupply;
            }
        }
    }

    // ── Currency formatter — uses the opportunity's currency ─────────────
    formatCurrency(value) {
        if (value === null || value === undefined || value === '') return '—';
        const num = Number(value);
        if (isNaN(num)) return value;
        const code = this.currencyCode || 'INR';
        const locale = code === 'INR' ? 'en-IN' : 'en-US';
        return new Intl.NumberFormat(locale, {
            style: 'currency',
            currency: code,
            minimumFractionDigits: 2,
            maximumFractionDigits: 2
        }).format(num);
    }

    // FOC values are always quoted in INR regardless of the opportunity currency.
    formatCurrencyINR(value) {
        if (value === null || value === undefined || value === '') return '—';
        const num = Number(value);
        if (isNaN(num)) return value;
        return new Intl.NumberFormat('en-IN', {
            style: 'currency',
            currency: 'INR',
            minimumFractionDigits: 2,
            maximumFractionDigits: 2
        }).format(num);
    }

    // ── Formatted rows for display (inputs still bind to raw rows) ────────
    get formattedRows() {
        return this.rows.map(r => ({
            ...r,
            listPriceFmt: this.formatCurrency(r.listPrice),
            baselineListPriceFmt: this.formatCurrency(r.baselineListPrice),
            unitPriceFmt: this.formatCurrency(r.unitPrice),
            totalPriceFmt: this.formatCurrency(r.totalPrice)
        }));
    }

    get isQuotePresented() {
        return (this.quoteStatus || '').toLowerCase() === 'presented';
    }

    get formattedSubtotal() {
        return this.formatCurrency(this.subtotal);
    }

    get formattedTotalPriceValue() {
        return this.formatCurrency(this.totalPriceValue);
    }

    get formattedIgstValue() {
        return this.formatCurrency(this.igstValue);
    }

    get formattedSgstValue() {
        return this.formatCurrency(this.sgstValue);
    }

    get formattedCgstValue() {
        return this.formatCurrency(this.cgstValue);
    }

    get formattedGrandTotal() {
        return this.formatCurrency(this.grandTotal);
    }

    get formattedDiscountValue() {
        if (this.discountValue === null || this.discountValue === undefined || this.discountValue === '') {
            return '—';
        }
        const num = Number(this.discountValue);
        return Number.isNaN(num) ? this.discountValue : `${num.toFixed(2)}%`;
    }

    get poSummaryFieldsLeft() {
        return [
            { key: 'subtotal', label: 'Subtotal', value: this.formattedSubtotal, className: 'rev-po-summary-inline rev-po-summary-inline--emphasis' },
            { key: 'discount', label: 'Discount', value: this.formattedDiscountValue, className: 'rev-po-summary-inline rev-po-summary-inline--emphasis' },
            { key: 'totalPrice', label: 'Total Price', value: this.formattedTotalPriceValue, className: 'rev-po-summary-inline rev-po-summary-inline--emphasis' }
        ];
    }

    get poSummaryFieldsRight() {
        return [
            { key: 'igst', label: 'IGST', value: this.formattedIgstValue, className: 'rev-po-summary-card' },
            { key: 'sgst', label: 'SGST', value: this.formattedSgstValue, className: 'rev-po-summary-card' },
            { key: 'cgst', label: 'CGST', value: this.formattedCgstValue, className: 'rev-po-summary-card' }
        ];
    }

    get poGrandTotalField() {
        return {
            label: 'Grand Total',
            value: this.formattedGrandTotal,
            className: 'rev-po-summary-card rev-po-summary-card--grand-total'
        };
    }

    get isQuoteAccepted() {
        return (this.quoteStatus || '').toLowerCase() === 'accepted';
    }

    get isFinishDisabled() {
        const noSelection = !this.rows.some(r => r.selected);
        const hasListPriceErrors = this.rows.some(r => r.listPriceError);
        const hasUnitPriceErrors = this.rows.some(r => r.unitPriceError);
        const missingRequired = !this.quotationType;
        return noSelection || hasListPriceErrors || hasUnitPriceErrors || missingRequired;
    }

    get isEditMode() {
        return !!this.quoteId;
    }

    get finishButtonLabel() {
        return this.isEditMode ? 'Save' : 'Save & Finish';
    }

    get hasFocRows() {
        return Array.isArray(this.focItems) && this.focItems.length > 0;
    }

    get selectedOptionalIds() {
        try {
            return (this.rows || [])
                .filter(r => r && r.selected === true && r.pricebookEntryId)
                .map(r => r.pricebookEntryId);
        } catch (e) {
            return [];
        }
    }

    get hasOptionalRows() {
        return Array.isArray(this.optionalRows) && this.optionalRows.length > 0;
    }

    get warrantyTermsValue() {
        return this.warrantyTerms;
    }

    get paymentTermsIsChangedAndNotConfirmed() {
        return this._paymentTermsChangedByUser
            && this.paymentTerms !== this.DEFAULT_PAYMENT_TERMS;
    }

    get focRows() {
        return (this.focItems || []).map((f, idx) => {
            const isInkarp = f.inkarpFOC === true;
            const brandTxt = f.brand ? f.brand : '-';
            const prodName = isInkarp ? (f.productName || '') : (f.thirdPartyProductName || '');
            const qty = Number(f.quantity || 1);
            const listPrice = isInkarp ? Number(f.focListPrice ?? f.focUnitPrice ?? 0) : null;
            let unitSalesPrice;
            let discount;
            if (isInkarp) {
                if (f.focUnitSalesPrice != null) {
                    unitSalesPrice = Number(f.focUnitSalesPrice);
                } else if (listPrice != null) {
                    unitSalesPrice = listPrice;
                } else {
                    unitSalesPrice = null;
                }
                if (f.focDiscount != null) {
                    discount = Number(f.focDiscount);
                } else if (listPrice > 0 && unitSalesPrice != null) {
                    discount = Number(((1 - (unitSalesPrice / listPrice)) * 100).toFixed(2));
                } else {
                    discount = null;
                }
            } else {
                unitSalesPrice = (f.valueInclGst == null) ? null : Number(f.valueInclGst);
                discount = null;
            }
            return {
                idx,
                typeLabel: isInkarp ? 'Inkarp' : 'Third-Party',
                productName: prodName || '-',
                productOrBrand: brandTxt,
                description: f.description || '',
                quantity: qty,
                listPrice: listPrice,
                listPriceFmt: isInkarp ? this.formatCurrencyINR(listPrice) : '—',
                unitSalesPrice: unitSalesPrice,
                unitSalesPriceFmt: this.formatCurrencyINR(unitSalesPrice),
                discount: discount,
                includeInQuote: f.includeInQuote !== false
            };
        });
    }

    get formattedOptionalRows() {
        return (this.optionalRows || []).map(r => ({
            ...r,
            unitPriceFmt: this.formatCurrency(r.unitPrice)
        }));
    }

    get isListPriceReadonly() {
        return !this.customLP;
    }

    handleCustomLPChange(event) {
        this.customLP = event.target.checked;
        if (this.customLP) {
            this.rows = this.rows.map(r => ({
                ...r,
                listPrice: r.editedListPrice !== null && r.editedListPrice !== undefined
                    ? r.editedListPrice
                    : r.listPrice,
                listPriceError: null
            }));
        } else {
            this.rows = this.rows.map(r => ({
                ...r,
                editedListPrice: r.listPrice,
                listPrice: r.baselineListPrice,
                listPriceError: null
            }));
        }
    }

    handleDeliveryTermsChange(event) { this.deliveryTerms = event.target.value; }
    handleWarrantyTermsChange(event) {
        this.warrantyTerms = event.detail?.value ?? event.target?.value;
    }
    handleAmcChange(event) {
        this.amc = event.target.value;
        this.enterAmcValue = event.target.value;
    }
    handleQuoteSubjectChange(event) { this.quoteSubject = event.target.value; }
    handlePlaceOfSupplyChange(event) { this.placeOfSupply = event?.detail?.value ?? event?.target?.value ?? null; }
    handlePoNumberChange(event) { this.poNumber = event?.detail?.value ?? event?.target?.value ?? null; }
    handlePoValueChange(event) {
        const value = event?.detail?.value ?? event?.target?.value;
        this.poValue = value === '' || value === undefined ? null : value;
    }
    handlePoDateChange(event) { this.poDate = event?.detail?.value ?? event?.target?.value ?? null; }

    handleRowSelect(event) {
        const id = event.target.dataset.id;
        const checked = event.target.checked;
        this.rows = this.rows.map(r =>
            r.pricebookEntryId === id ? { ...r, selected: checked } : r
        );
    }

    handleRemoveFoc(event) {
        const idx = Number(event.target.dataset.idx);
        this.focItems = this.focItems.filter((_, i) => i !== idx);
    }

    handleRemoveOptional(event) {
        const id = event.target.dataset.id;
        this.optionalRows = this.optionalRows.filter(r => r.id !== id);
    }

    handleUnitPriceChange(event) {
        const id = event.target.dataset.id;
        const rawVal = (event.target.value || '').toString().replace(/,/g, '');
        const unitPrice = rawVal === '' ? null : Number(rawVal);
        if (unitPrice !== null && isNaN(unitPrice)) {
            return;
        }
        this.rows = this.rows.map(r => {
            if (r.pricebookEntryId !== id) {
                return r;
            }
            return {
                ...r,
                unitPrice,
                unitPriceError: null
            };
        });
    }

    handleQuoteFileChange(event) {
        const file = event.target.files[0];
        if (!file) return;
        const reader = new FileReader();
        reader.onload = () => {
            this.quoteFileBase64 = reader.result.split(',')[1];
            this.quoteFileName = file.name;
        };
        reader.readAsDataURL(file);
    }

    handleFocFileChange(event) {
        const idx = Number(event.target.dataset.idx);
        const file = event.target.files[0];
        if (!file) return;
        const reader = new FileReader();
        reader.onload = () => {
            this.focItems = this.focItems.map((f, i) =>
                i === idx ? { ...f, fileBase64: reader.result.split(',')[1], fileName: file.name } : f
            );
        };
        reader.readAsDataURL(file);
    }

    handleDiscountChange(event) {
        const id = event.target.dataset.id;
        const rawVal = (event.target.value || '').toString().replace(/,/g, '');
        const discount = rawVal === '' ? null : Number(rawVal);
        if (discount !== null && (isNaN(discount) || discount < 0 || discount > 100)) {
            return;
        }
        this.rows = this.rows.map(r => {
            if (r.pricebookEntryId !== id) {
                return r;
            }
            return { ...r, discount, unitPriceError: null };
        });
    }

    handleListPriceChange(event) {
        const id = event.target.dataset.id;
        const rawVal = (event.target.value || '').toString().replace(/,/g, '');
        const val = rawVal === '' ? 0 : Number(rawVal);
        this.rows = this.rows.map(r => {
            if (r.pricebookEntryId !== id) return r;
            const baseline = r.baselineListPrice || 0;
            const error = (!isNaN(val) && val < baseline)
                ? 'List price cannot be less than standard list price (' + baseline + ')'
                : null;
            return {
                ...r,
                listPrice: isNaN(val) ? r.listPrice : val,
                editedListPrice: isNaN(val) ? r.editedListPrice : val,
                listPriceError: error
            };
        });
    }

    handleQtyChange(event) {
        const id = event.target.dataset.id;
        const rawVal = (event.target.value || '').toString().replace(/,/g, '');
        const newQty = rawVal === '' ? 1 : Number(rawVal);
        if (isNaN(newQty) || newQty <= 0) return;
        this.rows = this.rows.map(r => {
            if (r.pricebookEntryId !== id) return r;
            return { ...r, quantity: newQty };
        });
    }

    handleAddFOC() {
        const selectedIds = new Set(
            this.rows.filter(r => r.selected).map(r => r.pricebookEntryId)
        );
        this.rows = this.rows.map(r =>
            selectedIds.has(r.pricebookEntryId) ? { ...r, isFOC: true } : r
        );
    }

    handleFocIncludeChange(event) {
        const idx = Number(event.target.dataset.idx);
        const checked = event.target.checked;
        this.focItems = this.focItems.map((f, i) =>
            i === idx ? { ...f, includeInQuote: checked } : f
        );
    }

    handleOptionalIncludeChange(event) {
        const id = event.target.dataset.id;
        const checked = event.target.checked;
        this.optionalRows = this.optionalRows.map(r =>
            r.id === id ? { ...r, includeInQuote: checked } : r
        );
    }

    handlePaymentTermsChange(event) {
        const newVal = event?.detail?.value ?? event?.target?.value ?? '';
        this.paymentTerms = newVal || '';
        this._paymentTermsChangedByUser = true;
    }

    handleQuotationTypeChange(event) {
        this.quotationType = event?.detail?.value ?? event?.target?.value ?? null;
    }

    handleQuotationTermsChange(event) {
        this.quotationTerms = event?.detail?.value ?? event?.target?.value ?? null;
    }

    handleIqOqChange(event) {
        const val = event?.detail?.value ?? event?.target?.value ?? null;
        this.iqOq = val;
        this.maybeShowDisclaimer(val);
    }

    handlePqChange(event) {
        const val = event?.detail?.value ?? event?.target?.value ?? null;
        this.pq = val;
        this.maybeShowDisclaimer(val);
    }

    handleAdditionalAmcAfterWarrantyChange(event) {
        this.additionalAmcAfterWarranty = event?.detail?.value ?? event?.target?.value ?? null;
    }

    handleTransportationChargesChange(event) {
        this.transportationCharges = event?.detail?.value ?? event?.target?.value ?? null;
    }

    handleAdditionalWarrantyTermsChange(event) {
        this.additionalWarrantyTerms = event?.detail?.value ?? event?.target?.value ?? null;
    }

    // Include in Quote change handlers
    handleIncludeIqoqChange(event) {
        this.includeIqoq = event?.detail?.value ?? event?.target?.checked ?? false;
    }
    handleIncludePqChange(event) {
        this.includePq = event?.detail?.value ?? event?.target?.checked ?? false;
    }
    handleIncludeAmcChange(event) {
        this.includeAmc = event?.detail?.value ?? event?.target?.checked ?? false;
    }
    handleIncludeTransportationChange(event) {
        this.includeTransportation = event?.detail?.value ?? event?.target?.checked ?? false;
    }
    handleIncludeAdditionalWarrantyChange(event) {
        this.includeAdditionalWarranty = event?.detail?.value ?? event?.target?.checked ?? false;
    }

    // Placeholder input handlers
    handleEnterIqoqValueChange = (e) => { this.enterIqoqValue = e.target.value || null; }
    handleEnterPqValueChange = (e) => { this.enterPqValue = e.target.value || null; }
    handleEnterAmcValueChange = (e) => {
        this.enterAmcValue = e.target.value || null;
        this.amc = this.enterAmcValue;
    }
    handleTransChargesValueChange = (e) => { this.transChargesValue = e.target.value || null; }
    handleAddlWarrantyTermsValueChange = (e) => { this.addlWarrantyTermsValue = e.target.value || null; }
    handleEnterAmcValue2Change = (e) => { this.enterAmcValue2 = e.target.value || null; }
    handleEnterNoOfYearsChange = (e) => { this.enterNoOfYears = e.target.value || null; }

    get effectiveIqOq() {
        if (this.iqOq) return this.iqOq;
        try {
            const iqField = this.template.querySelector('lightning-input-field[field-name="IQ_OQ__c"]');
            return iqField?.value || null;
        } catch (e) {
            return null;
        }
    }

    get effectivePq() {
        if (this.pq) return this.pq;
        try {
            const pqField = this.template.querySelector('lightning-input-field[field-name="PQ__c"]');
            return pqField?.value || null;
        } catch (e) {
            return null;
        }
    }

    get hasEffectiveIqOq() {
        return !!this.effectiveIqOq;
    }

    get hasEffectivePq() {
        return !!this.effectivePq;
    }

    get showEnterValueIqOq() {
        const v = (this.effectiveIqOq || '').toLowerCase().trim();
        return v === 'charged extra' || v === 'chargeable extra';
    }
    get showEnterValuePq() {
        const v = (this.effectivePq || '').toLowerCase().trim();
        return v === 'charged extra' || v === 'chargeable extra';
    }
    get showEnterValueAmc() {
        return (this.additionalAmcAfterWarranty || '').toLowerCase() === 'required';
    }
    get showTransportationChargesValue() {
        return (this.transportationCharges || '').toLowerCase() === 'yes';
    }
    get showAdditionalWarrantyTermsValue() {
        return (this.additionalWarrantyTerms || '').toLowerCase() === 'yes';
    }

    get effectiveQuotationType() {
        if (this.quotationType) {
            return this.quotationType;
        }
        try {
            const quotationTypeField = this.template.querySelector('lightning-input-field[field-name="Quotation_Type__c"]');
            return quotationTypeField?.value || null;
        } catch (e) {
            return null;
        }
    }

    get showQuotationTerms() {
        return (this.effectiveQuotationType || '').toLowerCase() === 'fc';
    }

    @api initialEnterNoOfYears = null;

    openFocModal = () => { this.showFocModal = true; }
    closeFocModal = () => { this.showFocModal = false; }

    openOptionalModal = () => { this.showOptionalModal = true; }
    closeOptionalModal = () => { this.showOptionalModal = false; }

    handleOptionalAdd = (e) => {
        const rows = e?.detail?.rows || [];
        const normalized = rows.map(r => ({
            id: r.pricebookEntryId,
            name: r.productName,
            code: r.productCode,
            unitPrice: r.unitPrice,
            quantity: 1,
            includeInQuote: true
        }));
        const seen = new Set();
        const merged = [...this.optionalRows, ...normalized].filter(x => {
            if (!x || !x.id) return false;
            if (seen.has(x.id)) return false;
            seen.add(x.id);
            return true;
        });
        this.optionalRows = merged;
        this.showOptionalModal = false;
    }

    onFocToggle = (e) => {
        const checked = e.target.checked;
        this.focForm = {
            ...this.focForm,
            inkarpFOC: checked,
            focDiscount: null,
            focUnitSalesPrice: null
        };
    }
    onFocProductChange = async (e) => {
        const valueArr = e?.detail?.value || e?.detail?.recordId || e?.target?.value || null;
        const rid = Array.isArray(valueArr) ? valueArr[0] : valueArr;
        this.focForm = { ...this.focForm, productId: rid || null };
        try {
            if (this.focForm.inkarpFOC === true && this.focForm.productId && this.pricebookId) {
                const res = await getVendorAndListPrice({
                    productId: this.focForm.productId,
                    pricebookId: this.pricebookId,
                    opportunityId: this.opportunityId
                });
                const vp = res?.vendorPrincipalName || '';
                const lp = Number(res?.unitPrice || 0);
                const qty = Number(this.focForm.quantity || 1);
                const disc = this.focForm.focDiscount;
                const usp = (disc == null || disc === '')
                    ? lp
                    : parseFloat((lp * (1 - (Number(disc)/100))).toFixed(2));
                this.focForm = {
                    ...this.focForm,
                    brand: vp,
                    productName: res?.productName || '',
                    description: res?.description || '',
                    focUnitPrice: lp,
                    focUnitSalesPrice: usp,
                    valueInclGst: parseFloat((usp * qty).toFixed(2))
                };
            }
        } catch (err) {
            // benign: leave defaults if fetch fails
        }
    }

    onFocBrand = (e) => { this.focForm = { ...this.focForm, brand: e.target.value }; }
    onFocDescription = (e) => { this.focForm = { ...this.focForm, description: e.target.value }; }
    onFocQty = (e) => {
        const qty = Number(e.target.value || 1);
        if (this.focForm.inkarpFOC === true) {
            const usp = Number(this.focForm.focUnitSalesPrice || 0);
            this.focForm = { ...this.focForm, quantity: qty, valueInclGst: parseFloat((usp * qty).toFixed(2)) };
        } else {
            this.focForm = { ...this.focForm, quantity: qty };
        }
    }
    onFocValue = (e) => { this.focForm = { ...this.focForm, valueInclGst: (e.target.value === '' ? null : Number(e.target.value)) }; }
    onFocDiscountChange = (e) => {
        const disc = e.target.value === '' ? null : Number(e.target.value);
        if (disc != null && (isNaN(disc) || disc < 0 || disc > 100)) return;
        const lp = Number(this.focForm.focUnitPrice || 0);
        const qty = Number(this.focForm.quantity || 1);
        const usp = disc == null ? lp : parseFloat((lp * (1 - (disc / 100))).toFixed(2));
        this.focForm = {
            ...this.focForm,
            focDiscount: disc,
            focUnitSalesPrice: usp,
            valueInclGst: parseFloat(((usp || 0) * qty).toFixed(2))
        };
    }
    onFocUnitSalesChange = (e) => {
        const usp = e.target.value === '' ? null : Number(e.target.value);
        if (usp != null && isNaN(usp)) return;
        const lp = Number(this.focForm.focUnitPrice || 0);
        const qty = Number(this.focForm.quantity || 1);
        let disc = null;
        if (lp > 0 && usp != null) {
            disc = parseFloat(((1 - (usp / lp)) * 100).toFixed(2));
            if (disc < 0) disc = 0;
            if (disc > 100) disc = 100;
        }
        this.focForm = {
            ...this.focForm,
            focUnitSalesPrice: usp,
            focDiscount: disc,
            valueInclGst: parseFloat(((usp || 0) * qty).toFixed(2))
        };
    }

    saveFocDraft = () => {
        const f = { ...this.focForm };

        if (f.inkarpFOC === true && !f.productId) {
            const picker = this.template.querySelector('lightning-record-picker');
            if (picker && picker.value) {
                f.productId = picker.value;
            }
            if (!f.productId) {
                const lif = this.template.querySelector('lightning-input-field[field-name="Product__c"]') || this.template.querySelector('lightning-input-field');
                if (lif && lif.value) {
                    f.productId = lif.value;
                }
            }
        }

        if (f.inkarpFOC === true && !f.productId) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Product required',
                message: 'Product lookup is mandatory for Inkarp FOC.',
                variant: 'error'
            }));
            return;
        }

        this.focItems = [...this.focItems, f];
        this.focForm = {
            inkarpFOC: false,
            productId: null,
            productName: '',
            brand: '',
            description: '',
            quantity: 1,
            valueInclGst: null,
            focUnitPrice: null,
            focDiscount: null,
            focUnitSalesPrice: null,
            fileName: null,
            fileBase64: null,
            includeInQuote: true,
            thirdPartyProductName: ''
        };
        this.showFocModal = false;
    }

    handleAddOptional() {
        const selectedIds = new Set(
            this.rows.filter(r => r.selected).map(r => r.pricebookEntryId)
        );
        this.rows = this.rows.map(r =>
            selectedIds.has(r.pricebookEntryId) ? { ...r, isOptional: true } : r
        );
    }

    handleBack() {
        this.dispatchEvent(new CustomEvent('back', { bubbles: true, composed: true }));
    }

    handleFinish() {
        const finishDetail = this.buildFinishDetail();
        if (!finishDetail) {
            return;
        }

        this.pendingFinishPayload = finishDetail;

        if (!this.isEditMode) {
            this.showCreateSaveDisclaimer = true;
            return;
        }

        if (this.isQuotePresented && !this.hasAcknowledgedPresentedSaveDisclaimer) {
            this.showPresentedSaveDisclaimer = true;
            return;
        }

        this.proceedWithFinish();
    }

    buildFinishDetail() {
        const items = this.rows
            .filter(r => r.selected === true)
            .map(r => {
                const edited = this.customLP === true
                    && r.listPrice !== r.baselineListPrice;
                return {
                    pricebookEntryId: r.pricebookEntryId,
                    quantity: r.quantity,
                    discount: (r.discount !== null && r.discount !== undefined) ? r.discount : null,
                    unitPriceOverride: (r.unitPrice !== null && r.unitPrice !== undefined) ? r.unitPrice : null,
                    listPrice: edited ? r.listPrice : null,
                    listPriceEdited: edited,
                    isFOC: r.isFOC === true,
                    isOptional: r.isOptional === true,
                    productCode: r.productCode || null,
                    productName: r.productName || null
                };
            });

        const focItems = (this.focItems || []).map(f => ({
            inkarpFOC: f.inkarpFOC === true,
            productId: f.productId || null,
            brand: f.brand || null,
            description: f.description || null,
            quantity: f.quantity || 1,
            valueInclGst: f.valueInclGst || 0,
            productName: f.productName || null,
            focListPrice: f.focListPrice ?? f.focUnitPrice ?? null,
            focDiscount: f.focDiscount ?? null,
            focUnitSalesPrice: f.focUnitSalesPrice ?? null,
            fileName: f.fileName || null,
            fileBase64: f.fileBase64 || null,
            includeInQuote: f.includeInQuote !== false,
            thirdPartyProductName: f.thirdPartyProductName || null
        }));

        const optionalItems = (this.optionalRows || []).map(r => ({
            pricebookEntryId: r.id || null,
            productName: r.name || null,
            productCode: r.code || null,
            quantity: r.quantity || 1,
            unitPrice: r.unitPrice || null,
            includeInQuote: r.includeInQuote !== false
        }));

        return {
            customLP: this.customLP,
            items,
            focItems,
            optionalItems,
            paymentTerms: this.paymentTerms,
            quotationType: this.quotationType,
            quotationTerms: this.quotationTerms || null,
            iqOq: this.effectiveIqOq,
            pq: this.effectivePq,
            quoteFileName: this.quoteFileName || null,
            quoteFileBase64: this.quoteFileBase64 || null,
            deliveryTerms: this.deliveryTerms || null,
            warrantyTerms: this.warrantyTerms || null,
            amc: this.enterAmcValue || this.amc || null,
            placeOfSupply: this.placeOfSupply || null,
            poNumber: this.poNumber || null,
            poValue: this.poValue ?? null,
            poDate: this.poDate || null,
            quoteSubject: this.quoteSubject || null,

            // Controlling picklists
            additionalAmcAfterWarranty: this.additionalAmcAfterWarranty || null,
            transportationCharges: this.transportationCharges || null,
            additionalWarrantyTerms: this.additionalWarrantyTerms || null,

            // Include in Quote flags
            includeIqoq: this.includeIqoq === true,
            includePq: this.includePq === true,
            includeAmc: this.includeAmc === true,
            includeTransportation: this.includeTransportation === true,
            includeAdditionalWarranty: this.includeAdditionalWarranty === true,

            // New placeholder-driven text values
            enterIqoqValue: this.enterIqoqValue || null,
            enterPqValue: this.enterPqValue || null,
            enterAmcValue: this.enterAmcValue ?? this.amc ?? null,
            transChargesValue: this.transChargesValue || null,
            addlWarrantyTermsValue: this.addlWarrantyTermsValue || null,
            enterAmcValue2: this.enterAmcValue2 || null,
            enterNoOfYears: this.enterNoOfYears || null
        };
    }

    proceedWithFinish() {
        if (!this.pendingFinishPayload) {
            return;
        }

        this.isSaving = true;
        this.dispatchEvent(new CustomEvent('finish', {
            detail: this.pendingFinishPayload,
            bubbles: true,
            composed: true
        }));
        this.pendingFinishPayload = null;
    }

    // Ensure edit-mode picklist values are reflected into showEnterValue* conditions
    renderedCallback() {
        try {
            if (this.quoteId) {
                const quotationTypeField = this.template.querySelector('lightning-input-field[field-name="Quotation_Type__c"]');
                if (quotationTypeField && quotationTypeField.value && this.quotationType !== quotationTypeField.value) {
                    this.quotationType = quotationTypeField.value;
                }
                const iq = this.template.querySelector('lightning-input-field[field-name="IQ_OQ__c"]');
                if (iq && iq.value && this.iqOq !== iq.value) {
                    this.iqOq = iq.value;
                }
                const pq = this.template.querySelector('lightning-input-field[field-name="PQ__c"]');
                if (pq && pq.value && this.pq !== pq.value) {
                    this.pq = pq.value;
                }
            }
        } catch (e) {
            // no-op
        }
    }

    // ── Disclaimer helpers ───────────────────────────────────────────────
    maybeShowDisclaimer(val) {
        const v = (val || '').toLowerCase().trim();
        if (v === 'charged extra' || v === 'chargeable extra') {
            this.showDisclaimer = true;
        }
    }
    closeDisclaimer = () => { this.showDisclaimer = false; }
    acknowledgeDisclaimer = () => { this.showDisclaimer = false; }

    closeCreateSaveDisclaimer = () => {
        this.showCreateSaveDisclaimer = false;
        this.pendingFinishPayload = null;
    }

    acknowledgeCreateSaveDisclaimer = () => {
        this.showCreateSaveDisclaimer = false;
        this.proceedWithFinish();
    }

    closePresentedSaveDisclaimer = () => {
        this.showPresentedSaveDisclaimer = false;
        this.pendingFinishPayload = null;
    }

    acknowledgePresentedSaveDisclaimer = () => {
        this.hasAcknowledgedPresentedSaveDisclaimer = true;
        this.showPresentedSaveDisclaimer = false;
        this.proceedWithFinish();
    }
}