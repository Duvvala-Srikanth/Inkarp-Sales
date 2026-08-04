import { LightningElement, track, api } from 'lwc';
import searchUsersAndQueues from '@salesforce/apex/LeadOwnerLookupController.searchUsersAndQueues';
import getOwnerName from '@salesforce/apex/LeadOwnerLookupController.getOwnerName';
import { FlowAttributeChangeEvent } from 'lightning/flowSupport';

export default class LeadOwnerLookup extends LightningElement {

    @track searchTerm = '';
    @track results = [];
    @track isOpen = false;
    @track isLoading = false;
    _selectedOwnerId; // 🔥 Flow variable
    selectedOwnerName;
    errorMsg; 
    @api isReadOnly = false;
    _currentOwnerId;
    @api
    get currentOwnerId() {
        return this._currentOwnerId;
    }

    set currentOwnerId(value) {
        this._currentOwnerId = value;
        console.log('the current owner Id :',value);
        if (value) {
            this.selectedOwnerId = value;
        }
    }
    @api refreshKey;
    renderedCallback() {
        if (this.refreshKey) {
            this.fetchOwnerName();
        }
    }
    @api
    get selectedOwnerId() {
        return this._selectedOwnerId;
    }

    set selectedOwnerId(value) {
        this._selectedOwnerId = value;
        console.log('the selected owner Id :',value);
        if (value) {
            this.fetchOwnerName(); // 🔥 This ensures UI updates ALWAYS
        }
    }
    // connectedCallback() {
    //     if (this.currentOwnerId) {
    //         this.selectedOwnerId = this.currentOwnerId;
    //         this.fetchOwnerName();
    //     }
    // }
    get hasResults() {
        return this.results.length > 0;
    }

    get dropdownClass() {
        return 'slds-combobox slds-dropdown-trigger slds-dropdown-trigger_click';
    }

    handleInput(event) {
        this.searchTerm = event.target.value;

        if (this.searchTerm.length < 2) {
            this.results = [];
            this.isOpen = false;
            return;
        }

        this.isLoading = true;

        searchUsersAndQueues({ searchTerm: this.searchTerm })
            .then(data => {
                this.results = data.map(r => ({
                    ...r,
                    icon: r.type === 'User' ? 'standard:user' : 'standard:queue'
                }));
                this.isOpen = true;
                this.isLoading = false;
            })
            .catch(error => {
                console.error(error);
                this.isLoading = false;
            });
    }

    handleSelect(event) {
        const id = event.currentTarget.dataset.id;
        const name = event.currentTarget.dataset.name;

        this.selectedOwnerName = name;
        this.selectedOwnerId = id;

        // 🔥 Send value to Flow
        this.dispatchEvent(new FlowAttributeChangeEvent('selectedOwnerId', this.selectedOwnerId));
        this.searchTerm = this.selectedOwnerName;
        this.isOpen = false;
        
        this.errorMsg = '';
    }

    handleRemove() {
        this.selectedOwnerName = null;
        this.selectedOwnerId  = null;

        this.dispatchEvent(new FlowAttributeChangeEvent('selectedOwnerId', null));
    }

    handleFocus() {
        if (this.results.length > 0) {
            this.isOpen = true;
        }
    }

    fetchOwnerName() {
        getOwnerName({ ownerId: this.selectedOwnerId })
            .then(name => {
                this.selectedOwnerName = name;
            })
            .catch(error => {
                console.error(error);
            });
    }
    handleBlur() {
        setTimeout(() => {
            this.isOpen = false;
        }, 200);
    }

    // 🔥 Validation for Flow
    @api validate() {
        if (!this.selectedOwnerId) {
            this.errorMsg = 'Owner is required';
            return {
                isValid: false,
                errorMessage: 'Please select an Owner'
            };
        }
        this.errorMsg = null;
        return { isValid: true };
    }
}