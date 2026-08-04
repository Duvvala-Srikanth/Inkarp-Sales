import { LightningElement, api, track } from 'lwc';
import findRecords from '@salesforce/apex/LookupController.findRecords';

export default class LwcCustomLookup extends LightningElement {
    @api objectname;
    @api fieldname;
    @api iconname;
    @api selectrecordid;
    @api selectrecordname;
    
    @track searchKey = '';
    @track searchResults = [];
    
    handleSearchInput(event) {
        this.searchKey = event.target.value;
        this.search();
    }

    search() {
        if (this.searchKey.length >= 2) {
            findRecords({ searchKey: this.searchKey, objectName: this.objectname, fieldName: this.fieldname })
                .then(result => {
                    this.searchResults = result;
                })
                .catch(error => {
                    console.error('Error:', error);
                });
        } else {
            this.searchResults = [];
        }
    }

    handleSelect(event) {
        const selectedId = event.currentTarget.dataset.id;
        const selectedRecord = this.searchResults.find(record => record.Id === selectedId);
        this.selectrecordid = selectedRecord.Id;
        this.selectrecordname = selectedRecord.Name;
        this.dispatchEvent(new CustomEvent('selected', {
            detail: {
                currentRecId: this.selectrecordid,
                currentRecName: this.selectrecordname
            }
        }));
        this.searchResults = [];
    }
}