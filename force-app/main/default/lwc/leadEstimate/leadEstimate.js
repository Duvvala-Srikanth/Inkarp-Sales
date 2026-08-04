import { LightningElement, api, wire, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import { getRecordNotifyChange } from 'lightning/uiRecordApi';
import searchProducts      from '@salesforce/apex/LeadEstimateController.searchProducts';
import getExistingEstimate from '@salesforce/apex/LeadEstimateController.getExistingEstimate';
import saveEstimate        from '@salesforce/apex/LeadEstimateController.saveEstimate';
import generateAndAttachPDF from '@salesforce/apex/LeadEstimateController.generateAndAttachPDF';
import getEstimatePDFUrl from '@salesforce/apex/LeadEstimateController.getEstimatePDFUrl';
import { NavigationMixin } from 'lightning/navigation';
import sendEstimateEmail  from '@salesforce/apex/LeadEstimateController.sendEstimateEmail';
import getLeadForPDF      from '@salesforce/apex/LeadEstimateController.getLeadForPDF';

const SEARCH_DELAY_MS = 300;



export default class LeadEstimate extends NavigationMixin(LightningElement)  {

    @api recordId;

    @track lineItems      = [];
    @track searchResults  = [];
    @track searchTerm     = '';
    @track isLoading      = false;
    @track showDropdown   = false;
    @track errorMessage   = '';
    @track successMessage = '';
    @track showEmailModal = false;
    @track leadEmail      = '';
    @track currencyCode   = 'USD';


    _searchTimeout    = null;
    _wiredEstimateRef = null;

    @track showClearModal = false;

    // ─────────────────────────────────────────────
    // Wire: load existing estimate on record open
    // ─────────────────────────────────────────────
    @wire(getExistingEstimate, { leadId: '$recordId' })
    wiredEstimate(result) {
        this._wiredEstimateRef = result;
        const { data, error } = result;

        if (data) {
            try {
                const parsed = JSON.parse(data);
                if (parsed.length > 0 && parsed[0].currencyCode) {
                    this.currencyCode = parsed[0].currencyCode;
                }
                this.lineItems = this._applyFormatting(parsed);
            } catch {
                this.lineItems = [];
            }
        } else if (error) {
            // Non-blocking — field may simply be empty
            this.lineItems = [];
        }
    }


    // ─────────────────────────────────────────────
    // Computed properties
    // ─────────────────────────────────────────────
    get hasLineItems() {
        return this.lineItems.length > 0;
    }

    get showEmptyState() {
        return !this.isLoading && this.lineItems.length === 0;
    }


    get hasSearchResults() {
        return this.searchResults.length > 0;
    }

    get grandTotal() {
        return this.lineItems.reduce((sum, item) => sum + item.lineTotal, 0);
    }

    get currencyFormatter() {
        return new Intl.NumberFormat('en-US', {
            style: 'currency',
            currency: this.currencyCode || 'USD',
            minimumFractionDigits: 2
        });
    }

    get formattedGrandTotal() {
        return this.currencyFormatter.format(this.grandTotal);
    }

    // ─────────────────────────────────────────────
    // Search handling with debounce
    // ─────────────────────────────────────────────
    handleSearchChange(event) {
        this.searchTerm = event.target.value;
        this._clearMessages();

        if (this._searchTimeout) {
            clearTimeout(this._searchTimeout);
        }

        if (this.searchTerm.trim().length < 2) {
            this.showDropdown  = false;
            this.searchResults = [];
            return;
        }

        // eslint-disable-next-line @lwc/lwc/no-async-operation
        this._searchTimeout = setTimeout(() => {
            this._performSearch();
        }, SEARCH_DELAY_MS);
    }

    _performSearch() {
        searchProducts({ searchTerm: this.searchTerm })
            .then(results => {
                if (results.length > 0) {
                    this.currencyCode = results[0].currencyCode;
                }
                this.searchResults = results.map(r => ({
                        ...r,
                        formattedUnitPrice: this.currencyFormatter.format(r.unitPrice)
                }));
                this.showDropdown  = true;
            })
            .catch(error => {
                this._showError(this._extractError(error));
                this.showDropdown = false;
            });
    }

    handleClearAll() {
        this.showClearModal = true;
    }

    handleClearCancel() {
        this.showClearModal = false;
    }
    // ─────────────────────────────────────────────
    // Product selection from dropdown
    // ─────────────────────────────────────────────
    handleProductSelect(event) {
    const { id, code, name, price, currency, gstrate } = event.currentTarget.dataset;
    const unitPrice = parseFloat(price);
    const gstRate   = gstrate ? parseFloat(gstrate) : 0;   // ← add this

    if (currency) {
        this.currencyCode = currency;
    }

    const alreadyAdded = this.lineItems.some(item => item.productId === id);
    if (alreadyAdded) {
        this._showError('This product has already been added to the estimate.');
        this._closeDropdown();
        return;
    }

    const newItem = {
        productId          : id,
        productCode        : code,
        productName        : name,
        unitPrice          : unitPrice,
        quantity           : 1,
        lineTotal          : unitPrice,
        currencyCode       : currency,
        gstRate            : gstRate,   // ← add this
        formattedUnitPrice : this.currencyFormatter.format(unitPrice),
        formattedLineTotal : this.currencyFormatter.format(unitPrice)
    };

    this.lineItems = [...this.lineItems, newItem];
    this._clearMessages();
    this._closeDropdown();
}

    // ─────────────────────────────────────────────
    // Quantity change handler
    // ─────────────────────────────────────────────
   handleQuantityChange(event) {
        const productId = event.target.dataset.id;
        let qty = parseInt(event.target.value, 10);

        if (isNaN(qty) || qty < 1) {
            qty = 1;
            event.target.value = 1;
        }

        this.lineItems = this.lineItems.map(item => {
            if (item.productId === productId) {
                const lineTotal = item.unitPrice * qty;
                return {
                    ...item,
                    quantity           : qty,
                    lineTotal          : lineTotal,
                    formattedLineTotal : this.currencyFormatter.format(lineTotal)
                };
            }
            return item;
        });
    }
    


    handleClearConfirm() {
        this.showClearModal = false;
        this.isLoading = true;
        saveEstimate({ leadId: this.recordId, estimateJson: '' })
            .then(() => {
                this.lineItems = [];
                this.isLoading = false;
                this._clearMessages();
                this._dispatchToast('success', 'Cleared', 'Estimate cleared successfully.');
                getRecordNotifyChange([{ recordId: this.recordId }]);
                return refreshApex(this._wiredEstimateRef);
            })
            .catch(error => {
                this.isLoading = false;
                this._showError(this._extractError(error));
            });
    }

    // ─────────────────────────────────────────────
    // Remove a product
    // ─────────────────────────────────────────────
    handleRemoveProduct(event) {
        const productId  = event.currentTarget.dataset.id;
        this.lineItems   = this.lineItems.filter(item => item.productId !== productId);
        this._clearMessages();
    }

    // ─────────────────────────────────────────────
    // Save estimate JSON
    // ─────────────────────────────────────────────
    handleSave() {
        this._saveEstimate(false);
        getRecordNotifyChange([{ recordId: this.recordId }]);
    }

    // ─────────────────────────────────────────────
    // Save estimate JSON + generate PDF
    // ─────────────────────────────────────────────
    handleSaveAndGeneratePDF() {
        this._saveEstimate(true);
        getRecordNotifyChange([{ recordId: this.recordId }]);
    }

    _saveEstimate(generatePDF) {
    if (this.lineItems.length === 0) {
        this._showError('Please add at least one product before saving.');
        return;
    }

    this.isLoading = true;
    this._clearMessages();

    const payload = this.lineItems.map(({ productId, productCode, productName, unitPrice, quantity, lineTotal, currencyCode, gstRate }) => ({
        productId, productCode, productName, unitPrice, quantity, lineTotal, currencyCode: currencyCode || this.currencyCode, gstRate : gstRate || 0
    }));

    saveEstimate({ leadId: this.recordId, estimateJson: JSON.stringify(payload) })
        .then(() => {
            if (generatePDF) {
                return generateAndAttachPDF({ leadId: this.recordId });
            }
            return null;
        })
        .then((docId) => {
            if (generatePDF) {
                const idToOpen = docId;
                if (idToOpen) {
                    this[NavigationMixin.Navigate]({
                        type: 'standard__namedPage',
                        attributes: {
                            pageName: 'filePreview'
                        },
                        state: {
                            selectedRecordId: idToOpen
                        }
                    });
                } else {
                    // Fallback to latest generated PDF if ID not returned
                    return getEstimatePDFUrl({ leadId: this.recordId }).then(latestId => {
                        if (latestId) {
                            this[NavigationMixin.Navigate]({
                                type: 'standard__namedPage',
                                attributes: {
                                    pageName: 'filePreview'
                                },
                                state: {
                                    selectedRecordId: latestId
                                }
                            });
                        }
                    });
                }
            }
            return null;
        })
        .then(() => {
            this.isLoading = false;
            const message = generatePDF
                ? 'Estimate saved, PDF generated, and opened in preview.'
                : 'Estimate saved successfully.';
            this._showSuccess(message);
            this._dispatchToast('success', 'Success', message);
            return refreshApex(this._wiredEstimateRef);
        })
        .catch(error => {
            this.isLoading = false;
            this._showError(this._extractError(error));
        });
    }

    // ─────────────────────────────────────────────
    // Clear all line items
    // ─────────────────────────────────────────────
    handleClearAll() {
        this.isLoading = true;
        saveEstimate({ leadId: this.recordId, estimateJson: '' })
            .then(() => {
                this.lineItems = [];
                this.isLoading = false;
                this._clearMessages();
                this._dispatchToast('success', 'Cleared', 'Estimate cleared successfully.');
                return refreshApex(this._wiredEstimateRef);
            })
            .catch(error => {
                this.isLoading = false;
                this._showError(this._extractError(error));
            });
    }

    handleViewPDF() {
    getEstimatePDFUrl({ leadId: this.recordId })
        .then(docId => {
            if (docId) {
                this[NavigationMixin.Navigate]({
                    type: 'standard__namedPage',
                    attributes: {
                        pageName: 'filePreview'
                    },
                    state: {
                        selectedRecordId: docId
                    }
                });
            } else {
                this._showError('No estimate PDF found. Please generate one first.');
            }
        })
        .catch(error => {
            this._showError(this._extractError(error));
        });
    }
    // ─────────────────────────────────────────────
    // Private helpers
    // ─────────────────────────────────────────────
    _applyFormatting(items) {
        return items.map(item => ({
            ...item,
            formattedUnitPrice : this.currencyFormatter.format(item.unitPrice),
            formattedLineTotal : this.currencyFormatter.format(item.lineTotal)
        }));
    }

    _closeDropdown() {
        this.showDropdown  = false;
        this.searchResults = [];
        this.searchTerm    = '';
    }

    _showError(message) {
        this.errorMessage   = message;
        this.successMessage = '';
    }

    _showSuccess(message) {
        this.successMessage = message;
        this.errorMessage   = '';
    }

    _clearMessages() {
        this.errorMessage   = '';
        this.successMessage = '';
    }

    _dispatchToast(variant, title, message) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    _extractError(error) {
        if (error?.body?.message) return error.body.message;
        if (error?.message)       return error.message;
        return 'An unexpected error occurred.';
    }
}